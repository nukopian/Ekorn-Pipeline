use v5.36;
use experimental qw(try);

package Ekorn::Pipeline::Futures;

# A prototype: stages running a block for each value that returns
# something to await, keeping several in flight in one process, while
# the stage waits on them. For I/O, such as HTTP requests, through a
# library giving Futures or promises: Net::Async::HTTP, anything on
# IO::Async, or Mojo::UserAgent.
#
# - in_futures($n, $block): results in the order the values came;
# - in_futures_any($n, $block): results as they're ready.
#
# The stage knows no event loop, and no one class. It takes whatever
# Future::AsyncAwait can await: a Future, such as IO::Async::Future, or
# a Mojo::Promise, through the methods await uses (AWAIT_IS_READY,
# AWAIT_ON_READY, AWAIT_GET, AWAIT_WAIT and AWAIT_CLONE), and waits by
# AWAIT_WAIT, which runs the loop it's tied to. The run itself stays
# synchronous.

use Carp                     qw(croak);
use Exporter                 qw(import);
use Future                   ();
use Scalar::Util             qw(blessed);
use Ekorn::Pipeline::Context qw(kept_origin);
use Ekorn::Pipeline::Errors  ();
use Ekorn::Pipeline::Gather  qw(gather);
use Ekorn::Pipeline::Stop    ();

our $VERSION   = 'v0.0.2';
our @EXPORT_OK = qw(in_futures in_futures_any);

# Croak at the line that called Ekorn::Pipeline.
our @CARP_NOT = @Ekorn::Pipeline::Errors::INTERNAL;

my @AWAIT = map { "AWAIT_$_" } qw(IS_READY ON_READY GET WAIT CLONE DONE);


# Whether it's something to await, as Future::AsyncAwait would.
sub _awaitable ($thing) {
    return blessed $thing && !grep { !$thing->can($_) } @AWAIT;
}


# As in_futures, passing each value's results on as soon as they're
# ready, so one slow value holds up none of the rest.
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
        # value's context, until its first await. What it returns is
        # awaited, or else is its results; what it throws, a failed
        # Future, so an error or a stop takes its turn among the results.
        my $start = sub ($value) {
            my $job = {origin => kept_origin};
            my $awaited;
            try {
                local $_ = $value;
                my @returned = $block->($value);
                $awaited
                    = @returned == 1 && _awaitable($returned[0])
                    ? $returned[0]
                    : Future->done(@returned);
            }
            catch ($e) {
                $awaited = Future->fail($e);
            }
            $job->{awaited} = $awaited;
            push @pending, $job;
            $awaited->AWAIT_ON_READY(sub (@) { push @ready, $job });
            return;
        };

        my $is_ready = sub ($job) { $job->{awaited}->AWAIT_IS_READY };

        # The next ready job whose results may go on: ordered, the
        # oldest, once it's ready; otherwise, the first to be ready.
        my $next_ready
            = $ordered
            ? sub () { @pending && $is_ready->($pending[0]) ? $pending[0] : undef }
            : sub () { $ready[0] };

        # Wait on what's given, by its own loop. Mojo's loop, already
        # running, as in a callback of it, can't be run again from
        # inside: a Future tied to it croaks, and a Mojo::Promise returns
        # at once, warning, still waiting, so the run would spin. So a
        # Mojo::Promise's loop is asked first, and what's still waiting
        # after any other croaks, naming why. IO::Async's runs again.
        my $running = q(Can't wait for a result: its event loop is already running, )
            . 'and a pipeline runs synchronously inside it';
        my $wait_on = sub ($awaited) {
            croak $running if $awaited->can('ioloop') && $awaited->ioloop->is_running;
            try { $awaited->AWAIT_WAIT }
            catch ($e) {
                # Its own failure, taken in its turn, unless it's still waiting.
                croak $running unless $awaited->AWAIT_IS_READY;
            }
            croak $running unless $awaited->AWAIT_IS_READY;
            return;
        };

        # Wait for a job that may go on: the oldest, ordered; otherwise,
        # any, by a new one of the oldest's kind, made ready by the first
        # of them to be.
        my $wait = sub () {
            return                                  if $next_ready->() || !@pending;
            return $wait_on->($pending[0]{awaited}) if $ordered;
            my $any = $pending[0]{awaited}->AWAIT_CLONE;
            for my $job (grep { !$is_ready->($_) } @pending) {
                $job->{awaited}
                    ->AWAIT_ON_READY(sub (@) { $any->AWAIT_DONE unless $any->AWAIT_IS_READY });
            }
            return $wait_on->($any);
        };

        # Futures are cancelled; a Mojo::Promise can't be, and is left
        # to settle, unheeded, as its loop next runs.
        my $cancel = sub () {
            for my $job (grep { !$is_ready->($_) } @pending) {
                $job->{awaited}->cancel if $job->{awaited}->can('cancel');
            }
            @pending = @ready = ();
            return;
        };

        # Take the ready jobs that may go on: their results, and a
        # stop's. A failure stops the taking; it's thrown once nothing
        # taken before it is left to pass on.
        my $take = sub () {
            my @results;
            while (my $job = $next_ready->()) {
                my($failed, $e, @got);
                try { @got = $job->{awaited}->AWAIT_GET }
                catch ($caught) { ($failed, $e) = (1, $caught) }
                return @results if $failed && @results;
                @pending = grep { $_ != $job } @pending;
                @ready   = grep { $_ != $job } @ready;
                if ($failed) {
                    $cancel->();
                    Ekorn::Pipeline::Stop->throw(@results,
                        $job->{origin}->gives(@$e[1 .. $#$e]))
                        if $e isa 'Ekorn::Pipeline::Stop';
                    die $e;    ## no critic (ErrorHandling::RequireCarping): the block's error as it was
                }
                push @results, $job->{origin}->gives(@got);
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
