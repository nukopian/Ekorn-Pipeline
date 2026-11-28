use v5.36;

package Ekorn::Pipeline::Workers;

# A prototype: stages running a block for each value in a pool of MCE
# workers (MCE::Child), sent values and sending results back on one
# MCE::Channel, so they run where MCE does, Windows included.
#
# - in_workers($n, $block): results in the order the values came;
# - in_workers_any($n, $block): results as they finish;
# - once_per($key, $n, $block, join => ...): the block run once per key,
#   in the workers, each value joined with its key's results.
#
# All three are made on Ekorn::Pipeline::Workers::Pool, below, which
# knows nothing of order or keys: it takes values tagged by its caller,
# and gives back what each finished with, tagged.

use Carp     qw(croak);
use Exporter qw(import);
use Ekorn::Pipeline;
use Ekorn::Pipeline::Context qw(kept_origin);
use Ekorn::Pipeline::Gather  qw(gather);
use Ekorn::Pipeline::Source  ();
use Ekorn::Pipeline::Stop    ();

our $VERSION   = 'v0.0.1';
our @EXPORT_OK = qw(in_workers in_workers_any once_per);

# For tests: the pids of every worker started.
our @FORKED;


sub _check_pool_args ($n, $block, $window, %options) {
    croak 'Expected a number of workers of 1 or more'
        unless defined $n && $n =~ m( \A [1-9] \d* \z )x;
    croak 'Expected a code reference' unless ref $block eq 'CODE';
    croak 'Expected a window at least the number of workers' if $window < $n;
    for my $part (qw(init done)) {
        croak "Expected $part to be a code reference"
            if defined $options{$part} && ref $options{$part} ne 'CODE';
    }
    croak 'Expected init_args to be an array reference'
        if defined $options{init_args} && ref $options{init_args} ne 'ARRAY';
    return;
}


# As in_workers, but passing each value's results on as soon as they're
# back, in the order they finish, so one slow value holds up none of the
# rest.
sub in_workers_any ($n, $block, %options) {
    return in_workers($n, $block, %options, ordered => 0);
}


sub in_workers ($n, $block, %options) {
    my $window  = $options{window}  // 2 * $n;
    my $ordered = $options{ordered} // 1;
    _check_pool_args($n, $block, $window, %options);
    return gather {
        my $pool = Ekorn::Pipeline::Workers::Pool->new($n, $block, %options);
        my @pending;     # in order: {seq, state => sent|done, kind, payload}
        my @finished;    # done, in the order they finished
        my %by_seq;
        my $next_seq = 0;

        my $collect = sub ($timeout) {
            for my $reply ($pool->poll($timeout)) {
                my($seq, $kind, $payload) = @$reply;
                my $job = $by_seq{$seq};
                @$job{qw(state kind payload)} = ('done', $kind, $payload);
                push @finished, $job;
            }
        };

        # The next finished job whose results may go on: ordered, the
        # oldest, once it's done; unordered, the first to have finished.
        my $next_done
            = $ordered
            ? sub () { @pending && $pending[0]{state} eq 'done' ? $pending[0] : undef }
            : sub () { $finished[0] };

        # Take the finished jobs that may go on: their results, and a
        # stop's. An error stops the taking; it's thrown once nothing
        # taken before it is left to pass on.
        my $take = sub () {
            my @results;
            while (my $job = $next_done->()) {
                return @results if $job->{kind} eq 'err' && @results;
                @pending  = grep { $_ != $job } @pending;
                @finished = grep { $_ != $job } @finished;
                delete $by_seq{$job->{seq}};
                die $job->{payload} if $job->{kind} eq 'err';    ## no critic (ErrorHandling::RequireCarping): the worker's error as it was
                if ($job->{kind} eq 'stop') {
                    @pending = @finished = ();
                    Ekorn::Pipeline::Stop->throw(
                        @results,
                        $job->{origin}->gives(@{ $job->{payload} }),
                    );
                }
                push @results, $job->{origin}->gives(@{ $job->{payload} });
            }
            return @results;
        };

        my $step = sub ($value) {
            my $job = {seq => $next_seq++, state => 'sent', origin => kept_origin};
            push @pending, $job;
            $by_seq{$job->{seq}} = $job;
            $pool->submit($job->{seq}, $value, _where());
            $collect->(0);
            # Wait while the window's full and nothing may go on yet.
            $collect->(undef) while @pending >= $window && !$next_done->();
            return $take->();
        };

        my $flush = sub () {
            my @results;
            while (@pending) {
                $collect->(undef) unless $next_done->();
                push @results, $take->();
            }
            return @results;
        };

        my $end = sub ($how) {
            $pool->shut_down($how);
            @pending = @finished = ();
            %by_seq  = ();
        };

        return {step => $step, flush => $flush, end => $end, holds => 1};
    };
}


# The block, given each distinct key once, in the workers; each value
# passed on as join gives it, from the value and its key's results. A
# key asked for while it's still being looked up waits for that lookup,
# rather than starting another. Keys are kept, with their results, for
# the run.
sub once_per ($key_of, $n, $block, %options) {
    my $window  = $options{window}  // 2 * $n;                            # keys in flight at most
    my $hold    = $options{hold}    // 1000;                              # values waiting, before we wait
    my $ordered = $options{ordered} // 1;
    my $join    = $options{join}    // sub ($value, @found) { @found };
    croak 'Expected a code reference for the key' unless ref $key_of eq 'CODE';
    croak 'Expected a code reference to join'     unless ref $join eq 'CODE';
    _check_pool_args($n, $block, $window, %options);
    return gather {
        my $pool = Ekorn::Pipeline::Workers::Pool->new($n, $block, %options);
        my %found;      # key => [kind, payload], once its lookup's back
        my %asked;      # key => 1, while its lookup's in flight
        my @waiting;    # in order: [value, key]

        my $collect = sub ($timeout) {
            for my $reply ($pool->poll($timeout)) {
                my($key, $kind, $payload) = @$reply;
                $found{$key} = [$kind, $payload];
                delete $asked{$key};
            }
        };

        # The waiting values whose keys are back, joined: ordered, from
        # the oldest, stopping at the first still waiting; unordered, all
        # of them. A key's error is thrown once nothing joined before it
        # is left to pass on; its stop, with them.
        my $take = sub () {
            my(@results, @still);
            while (my $wait = shift @waiting) {
                my($value, $key, $origin) = @$wait;
                my $found = $found{$key};
                unless ($found) {
                    if ($ordered) { unshift @waiting, $wait; last }
                    push @still, $wait;
                    next;
                }
                my($kind, $payload) = @$found;
                if ($kind eq 'err') {
                    if (@results) { unshift @waiting, $wait; last }
                    die $payload;    ## no critic (ErrorHandling::RequireCarping): the worker's error as it was
                }
                if ($kind eq 'stop') {
                    @waiting = @still = ();
                    Ekorn::Pipeline::Stop->throw(@results, $origin->gives(@$payload));
                }
                local $_ = $value;
                push @results, $origin->gives($join->($value, @$payload));
            }
            unshift @waiting, @still;
            return @results;
        };

        my $step = sub ($value) {
            my $key = do { local $_ = $value; $key_of->($value) };
            croak 'Expected a key for each value, not undef' unless defined $key;
            push @waiting, [$value, $key, kept_origin];
            unless ($found{$key} || $asked{$key}) {
                $asked{$key} = 1;
                $pool->submit($key, $key, _where());
            }
            $collect->(0);
            # Wait while the window's full of keys in flight, or too many
            # values wait behind one whose key isn't back.
            $collect->(undef)
                while %asked
                && (keys %asked >= $window
                    || (@waiting >= $hold && !$found{$waiting[0][1]}));
            return $take->();
        };

        # Take as the keys come back, so the flush gives its values in
        # the order they could go on. An error after values taken here
        # is thrown at the next take, and they're lost with the run: a
        # flush can't pass values on and then die.
        my $flush = sub () {
            my @results;
            while (@waiting) {
                push @results, $take->();
                $collect->(undef) if @waiting;
            }
            return @results;
        };

        my $end = sub ($how) {
            $pool->shut_down($how);
            %found   = %asked = ();
            @waiting = ();
        };

        return {step => $step, flush => $flush, end => $end, holds => 1};
    };
}


package Ekorn::Pipeline::Workers::Pool {

    use Carp         qw(croak);
    use Storable     ();
    use MCE::Channel ();
    use MCE::Child   ();

    # On Windows, where a worker is a clone of the program, MCE::Child
    # ignores posix_exit, and ends a worker with threads->exit if
    # threads is loaded, or CORE::exit, which tears down the clone's
    # copies of everything the parent held, if not.
    BEGIN { require threads if $^O eq 'MSWin32' }
    use Time::HiRes ();

    # A pool of $n workers, started together as the first value is sent
    # (D1), each running $block on one value at a time. Values go to the
    # workers on one channel, taken by whichever is free, and replies come
    # back on it the other way. A worker is set up by init, given
    # init_args, once, and whatever init returns follows the value in
    # each call of the block; done is given the same as the worker leaves
    # (D2).
    sub new ($class, $n, $block, %options) {
        return bless {
            owner     => undef,                       # the process that started the workers
            n         => $n,
            block     => $block,
            init      => $options{init},
            init_args => $options{init_args} // [],
            done      => $options{done},
            workers   => [],                          # MCE::Child objects
            channel   => undef,
            sent      => 0,                           # values sent, not yet replied to
            seq       => 0,
            tags      => {},                          # seq => the caller's tag
        }, $class;
    }


    # Send $value, tagged, with where it stands in its run.
    sub submit ($self, $tag, $value, $where) {
        $self->_start unless $self->{channel};
        my $seq = $self->{seq}++;
        # A context or an original that can't cross, such as a handle, is
        # left behind, and the block sees undef for both. Frozen here, and
        # sent as a string, so what can't cross fails before the channel
        # sees it: on Windows, a code reference given to MCE's channel to
        # freeze ended the whole program.
        my $frame = eval { Storable::nfreeze([$seq, $value, $where]) } // eval {
            Storable::nfreeze([
                $seq, $value, {%$where, context => undef, original => undef},
            ]);
        } // croak "in_workers can't send value #$seq to a worker: $@";
        $self->{channel}->send($frame);
        $self->{tags}{$seq} = $tag;
        $self->{sent}++;
        return;
    }


    sub in_flight ($self) { return $self->{sent} }


    # The replies ready now (timeout 0), or, with undef, at least one, if
    # any's in flight: each [tag, kind, payload]. A worker that's gone
    # while values are in flight is an error, not a hang: which value it
    # had is not known, as any free worker takes the next.
    sub poll ($self, $timeout) {
        return () unless $self->{sent};
        my @replies;
        my $wait = 0.0005;
        while (1) {
            while (defined(my $frame = $self->{channel}->recv2_nb)) {
                my($seq, $kind, $payload) = @{ Storable::thaw($frame) };
                if (!defined $seq) {    # a worker that couldn't start
                    croak "in_workers' worker couldn't be set up: $payload";
                }
                push @replies, [delete $self->{tags}{$seq}, $kind, $payload];
                $self->{sent}--;
            }
            last if @replies || defined $timeout;
            if (my @gone = grep { !$_->is_running } @{ $self->{workers} }) {
                $_->join for @gone;
                my %gone = map { $_->pid => 1 } @gone;
                $self->{workers} = [grep { !$gone{$_->pid} } @{ $self->{workers} }];
                croak sprintf "in_workers' worker %s exited with %d value%s in flight\n",
                    join(', ', map { $_->pid } @gone), $self->{sent},
                    $self->{sent} == 1 ? '' : 's';
            }
            Time::HiRes::sleep($wait);
            $wait *= 2 if $wait < 0.004;
        }
        return @replies;
    }


    # However the run ended: the channel's ended, so each worker leaves
    # once the values sent are done, as a worker isn't killed; and the
    # replies still coming are read and dropped, so none waits to send
    # one. Values sent can't be taken back: a worker waiting in recv
    # holds the channel's lock, and the parent's recv_nb would wait for
    # it. The window bounds how many are run after a stop.
    #
    # Only the process that started them ends them. On Windows a worker
    # is a clone of the parent, made mid-run, so as it leaves, its copy
    # of the parent's run ends too, and would end the parent's pool.
    sub shut_down ($self, $how) {
        my $channel = $self->{channel} or return;
        return unless $self->{owner} == $$;
        $channel->end;
        while (grep { $_->is_running } @{ $self->{workers} }) {
            1 while defined $channel->recv2_nb;
            Time::HiRes::sleep(0.001);
        }
        1 while defined $channel->recv2_nb;
        $_->join for @{ $self->{workers} };
        @$self{qw(workers channel sent tags)} = ([], undef, 0, {});
        return;
    }


    sub _start ($self) {
        my $channel = $self->{channel} = MCE::Channel->new(impl => 'Mutex');
        $self->{owner} = $$;
        STDOUT->flush;
        STDERR->flush;
        for (1 .. $self->{n}) {
            # posix_exit: a worker leaves by POSIX::_exit, destroying
            # nothing it inherited, such as the parent's database handle,
            # as DBIx-Squirrel's session found MCE otherwise decides for
            # itself, from $^S and the modules loaded.
            my $child = MCE::Child->create(
                {posix_exit => 1},
                \&Ekorn::Pipeline::Workers::_work,
                $self->@{ qw(block init init_args done) },
                $channel,
            );
            croak "in_workers couldn't start a worker: $!" unless $child;
            push @Ekorn::Pipeline::Workers::FORKED, $child->pid;
            push @{ $self->{workers} },             $child;
        }
        return;
    }
}

package Ekorn::Pipeline::Workers;

# Where the value being given to the stage stands in its run, as the
# block would see it, run in the stage: the run's context, whether a
# flush's values are going through, and the result's number and
# original. Asking for the original calls the source's original part,
# which a run otherwise calls only when a stage asks.
sub _where () {
    return {
        context  => Ekorn::Pipeline::run_context(),
        ending   => Ekorn::Pipeline::ending(),
        number   => Ekorn::Pipeline::Context::result_number(),
        original => Ekorn::Pipeline::Context::result_original(),
    };
}


# The worker's loop: set up, then take a value, run the block on it, and
# reply, until the channel's ended; then done.
#
# The block runs inside a run of its own, made for each value, so that
# Ekorn itself gives it the parent's context, through a source, and
# ending, by calling it from a flush when the parent was ending. The
# result's number and original are set by hand, in the one variable of
# Ekorn's that isn't lexical. A stop or an error is caught around the
# block, before the inner run sees it, and sent back as it was.
sub _work ($block, $init, $init_args, $done, $channel) {
    my @state;
    if ($init) {
        @state = eval { $init->(@$init_args) };
        if (my $error = $@) {
            $channel->send2(Storable::nfreeze([undef, err => "$error"]));
            return;
        }
    }
    my($value, $where, $kind, $payload);
    my $call = sub () {
        my @results = eval {
            local $Ekorn::Pipeline::CURRENT_RESULT
                = defined $where->{number}
                ? [$where->{number} - 1, $where->{original}]
                : undef;
            local $_ = $value;
            $block->($value, @state);
        };
        if (my $error = $@) {
            ($kind, $payload)
                = ref $error && $error isa 'Ekorn::Pipeline::Stop'
                ? (stop => [@{ $error }[1 .. $#$error]])
                : (err => "$error");
            return;
        }
        ($kind, $payload) = (ok => \@results);
        return;
    };
    my $stage = Ekorn::Pipeline::Gather->new(sub {
        return (
            sub { $where->{ending} ? ()        : $call->() },
            sub { $where->{ending} ? $call->() : () },
        );
    });
    my $source = Ekorn::Pipeline::Source->new(sub {
        my $given = 0;
        return {step => sub { $given++ ? () : 1 }, context => $where->{context}};
    });
    my $run = Ekorn::Pipeline->new($stage);
    while (defined(my $frame = $channel->recv)) {
        (my $seq, $value, $where) = @{ Storable::thaw($frame) };
        ($kind, $payload) = (err => "in_workers' worker ran nothing for value #$seq\n");
        $run->iterator($source)->all;
        my $reply
            = eval { Storable::nfreeze([$seq, $kind, $payload]) }
            // Storable::nfreeze([
                $seq, err => "in_workers can't send back the results of value #$seq: $@",
            ]);
        $channel->send2($reply);
    }
    $done->(@state) if $done;
    STDOUT->flush;
    STDERR->flush;
    return;
}

1;
