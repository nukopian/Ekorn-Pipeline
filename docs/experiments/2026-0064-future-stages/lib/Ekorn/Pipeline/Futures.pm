use v5.36;
use experimental qw(try);

package Ekorn::Pipeline::Futures;

# A prototype: stages running a block for each value that returns a
# Future, keeping several in flight in one process, while the stage
# waits on them. For I/O, such as HTTP requests, through a library
# giving Futures: Net::Async::HTTP, or anything on IO::Async.
#
# - in_futures($n, $block): results in the order the values came;
# - in_futures_any($n, $block): results as their Futures are ready.
#
# The stage knows no event loop. It waits by awaiting a Future, which a
# Future tied to a loop, such as IO::Async::Future, does by running its
# loop; the run itself stays synchronous.

use Carp                     qw(croak);
use Exporter                 qw(import);
use Future                   ();
use Scalar::Util             qw(blessed);
use Ekorn::Pipeline::Context qw(kept_origin);
use Ekorn::Pipeline::Gather  qw(gather);
use Ekorn::Pipeline::Stop    ();

our $VERSION   = 'v0.0.1';
our @EXPORT_OK = qw(in_futures in_futures_any);


# As in_futures, passing each value's results on as soon as its Future
# is ready, so one slow value holds up none of the rest.
sub in_futures_any ($n, $block, %options) {
    return in_futures($n, $block, %options, ordered => 0);
}


sub in_futures ($n, $block, %options) {
    croak 'Expected a number in flight of 1 or more'
        unless defined $n && $n =~ m( \A [1-9] \d* \z )x;
    croak 'Expected a code reference' unless ref $block eq 'CODE';
    my $ordered = $options{ordered} // 1;

    return gather {
        my @pending;    # jobs not yet passed on, in the order values came
        my @ready;      # ready jobs, in the order they became ready

        # Call the block in the stage, as a stage would, so it sees the
        # value's context, until its first await. What it returns is a
        # Future, or else its results; what it throws, a failed Future,
        # so an error or a stop takes its turn among the results.
        my $start = sub ($value) {
            my $job = {origin => kept_origin};
            my $future;
            try {
                local $_ = $value;
                my @returned = $block->($value);
                $future
                    = @returned == 1 && blessed $returned[0] && $returned[0]->isa('Future')
                    ? $returned[0]
                    : Future->done(@returned);
            }
            catch ($e) {
                $future = Future->fail($e);
            }
            $job->{future} = $future;
            push @pending, $job;
            $future->on_ready(sub { push @ready, $job });
            return;
        };

        # The next ready job whose results may go on: ordered, the
        # oldest, once it's ready; otherwise, the first to be ready.
        my $next_ready
            = $ordered
            ? sub () { @pending && $pending[0]{future}->is_ready ? $pending[0] : undef }
            : sub () { $ready[0] };

        # Wait for a job that may go on: the oldest, ordered; otherwise,
        # any, through copies, as wait_any cancels those it didn't need.
        my $wait = sub () {
            return if $next_ready->() || !@pending;
            if ($ordered) {
                $pending[0]{future}->await;
                return;
            }
            Future->wait_any(map { $_->{future}->without_cancel } @pending)->await;
            return;
        };

        my $cancel = sub () {
            $_->{future}->cancel for grep { !$_->{future}->is_ready } @pending;
            @pending = @ready = ();
            return;
        };

        # Take the ready jobs that may go on: their results, and a
        # stop's. A failure stops the taking; it's thrown once nothing
        # taken before it is left to pass on.
        my $take = sub () {
            my @results;
            while (my $job = $next_ready->()) {
                my $future = $job->{future};
                return @results if $future->is_failed && @results;
                @pending = grep { $_ != $job } @pending;
                @ready   = grep { $_ != $job } @ready;
                if ($future->is_failed) {
                    my($e) = $future->failure;
                    $cancel->();
                    Ekorn::Pipeline::Stop->throw(@results,
                        $job->{origin}->gives(@$e[1 .. $#$e]))
                        if $e isa 'Ekorn::Pipeline::Stop';
                    die $e;    ## no critic (ErrorHandling::RequireCarping): the block's error as it was
                }
                push @results, $job->{origin}->gives($future->get);
            }
            return @results;
        };

        my $step = sub ($value) {
            $start->($value);
            # Wait while as many are in flight as may be, and none may go on.
            $wait->() while @pending >= $n && !$next_ready->();
            return $take->();
        };

        my $flush = sub () {
            my @results;
            while (@pending) {
                $wait->();
                push @results, $take->();
            }
            return @results;
        };

        my $end = sub ($how) { $cancel->() };

        return {step => $step, flush => $flush, end => $end, holds => 1};
    };
}

1;
