use v5.36;

package Ekorn::Pipeline::Workers;

# A prototype: stages running a function for each value in a pool of
# workers, each a new perl, started fresh, not a clone of this one, and
# talked to on a socket of its own, so they run alike on Unix and on
# Windows. As a worker is a new perl, the block is named, as
# 'Module::function', which the worker loads, never a closure; so are
# init and done.
#
# - in_workers($n, $block): results in the order the values came;
# - in_workers_any($n, $block): results as they finish;
# - once_per($key, $n, $block, join => ...): the block run once per key,
#   in the workers, each value joined with its key's results.
#
# All three are made on Ekorn::Pipeline::Workers::Pool, below, which
# knows nothing of order or keys: it takes values tagged by its caller,
# and gives back what each finished with, tagged.

use Carp             qw(croak);
use Exporter         qw(import);
use Storable         ();
use IO::Socket::INET ();
use Ekorn::Pipeline;
use Ekorn::Pipeline::Context qw(kept_origin);
use Ekorn::Pipeline::Gather  qw(gather);
use Ekorn::Pipeline::Source  ();
use Ekorn::Pipeline::Stop    ();

our $VERSION   = 'v0.0.1';
our @EXPORT_OK = qw(in_workers in_workers_any once_per);

# For tests: the pids of every worker started.
our @FORKED;

# For tests: the pids of every worker reaped, with waitpid's answer, as
# kill 0 can't say on Windows, where a pid is soon another process's.
# A worker killed, whose end Windows leaves waitpid nothing of (-1),
# as Perl's kill there has already collected it, is put down as
# reaped, by its pid: it's gone.
our %REAPED;
our %KILLED;


sub _reap ($pid) {
    my $got = waitpid $pid, 0;
    $got = $pid if $got == -1 && delete $KILLED{$pid};
    $REAPED{$pid} = $got;
    return;
}


sub _kill (@pids) {
    $KILLED{$_} = 1 for @pids;
    kill 'KILL', @pids;
    return;
}


sub _check_pool_args ($n, $block, $window, %options) {
    croak 'Expected a number of workers of 1 or more'
        unless defined $n && $n =~ m( \A [1-9] \d* \z )x;
    _check_name(block => $block);
    croak 'Expected a window at least the number of workers' if $window < $n;
    for my $part (qw(init done)) {
        _check_name($part => $options{$part}) if defined $options{$part};
    }
    croak 'Expected init_args to be an array reference'
        if defined $options{init_args} && ref $options{init_args} ne 'ARRAY';
    return;
}


# A block, init or done is the name of a function, 'Module::function',
# which a new perl can load: never code, which it can't reach. It's
# loaded here too, so a name that's wrong croaks as the stage is made.
sub _check_name ($part, $name) {
    croak "Expected $part to be the name of a function, as 'Module::function': "
        . 'a worker is a new perl, which a closure in this one can\'t reach'
        if ref $name || !defined $name || $name !~ m( \A \w+ (?: :: \w+ )+ \z )x;
    _resolve($name)
        // croak "Expected $part to name a function, but there's no $name";
    return;
}


# The code a name gives, loading its module if it must; undef if none.
sub _resolve ($name) {
    my($module) = $name =~ m( \A (.+) :: \w+ \z )x;
    no strict 'refs';    ## no critic (TestingAndDebugging::ProhibitNoStrict)
    unless (defined &{ $name }) {
        (my $file = "$module.pm") =~ s( :: )(/)gx;
        eval { require $file; 1 } or return undef;    ## no critic (Subroutines::ProhibitExplicitReturnUndef)
    }
    return defined &{ $name } ? \&{ $name } : undef;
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

    use Carp             qw(croak);
    use IO::Select       ();
    use IO::Socket::INET ();
    use POSIX            ();
    use Storable         qw(nfreeze thaw);
    use Time::HiRes      qw(time);

    # A pool of $n workers, each a new perl, started together as the
    # first value is sent (D1), each running the named block on one value
    # at a time, and talking to the parent on a socket of its own, on the
    # loopback, which select can wait on, on Windows too.
    sub new ($class, $n, $block, %options) {
        return bless {
            n     => $n,
            setup => {
                block     => $block,
                init      => $options{init},
                init_args => $options{init_args} // [],
                done      => $options{done},
            },
            owner   => undef,
            workers => [],                # {pid, socket, busy => job or undef}
            queue   => [],                # jobs not yet sent: {tag, seq, value, where}
            select  => IO::Select->new,
            seq     => 0,
        }, $class;
    }


    # Queue $value, tagged, with where it stands in its run, and send it
    # if a worker's free.
    sub submit ($self, $tag, $value, $where) {
        $self->_start unless $self->{owner};
        push @{ $self->{queue} },
            {tag => $tag, seq => $self->{seq}++, value => $value, where => $where};
        $self->_dispatch;
        return;
    }


    # How many values are queued or with a worker.
    sub in_flight ($self) {
        return @{ $self->{queue} } + grep { defined $_->{busy} } @{ $self->{workers} };
    }


    # The replies that are ready within $timeout seconds (undef: wait for
    # one, if any's in flight), each [tag, kind, payload]; and the
    # workers freed are sent more. A worker gone without replying is that
    # value's error, as its socket says which it had.
    sub poll ($self, $timeout) {
        return () unless $self->in_flight;
        my @replies;
        for my $socket ($self->{select}->can_read($timeout)) {
            my($worker) = grep { $_->{socket} == $socket } @{ $self->{workers} };
            my $job     = $worker->{busy};
            my $frame   = Ekorn::Pipeline::Workers::_read_frame($socket);
            if (defined $frame) {
                my(undef, $kind, $payload) = @{ thaw($frame) };
                push @replies, [$job->{tag}, $kind, $payload];
            }
            else {
                Ekorn::Pipeline::Workers::_reap($worker->{pid});
                push @replies,
                    [
                        $job->{tag},
                        err =>
                        "in_workers' worker $worker->{pid} exited, status $?, with value #$job->{seq}\n",
                    ];
                $self->{workers} = [grep { $_ != $worker } @{ $self->{workers} }];
            }
            $worker->{busy} = undef;
            $self->{select}->remove($socket);
        }
        $self->_dispatch;
        return @replies;
    }


    # However the run ended: close each worker's socket, so an idle one
    # runs done and exits; kill one still working, unless the run was
    # done. Only the process that started them ends them.
    sub shut_down ($self, $how) {
        return unless $self->{owner} && $self->{owner} == $$;
        my @workers = @{ $self->{workers} };
        for my $worker (@workers) {
            Ekorn::Pipeline::Workers::_kill($worker->{pid})
                if defined $worker->{busy} || ($how ne 'done' && @{ $self->{queue} });
            close $worker->{socket};
        }
        Ekorn::Pipeline::Workers::_reap($_->{pid}) for @workers;
        @$self{qw(workers queue owner)} = ([], [], undef);
        $self->{select} = IO::Select->new;
        return;
    }


    # Send queued values to idle workers.
    sub _dispatch ($self) {
        my $queue = $self->{queue};
        while (@$queue) {
            my($worker) = grep { !defined $_->{busy} } @{ $self->{workers} };
            last unless $worker;
            my $job = shift @$queue;
            # Where the value stands in the run goes with it. A context or
            # an original that can't cross, such as a handle, is left
            # behind, and the block sees undef for both.
            my($seq, $value, $where) = @$job{qw(seq value where)};
            my $frame = eval { nfreeze([$seq, $value, $where]) } // eval {
                nfreeze([$seq, $value, {%$where, context => undef, original => undef}]);
            } // croak "in_workers can't send value #$seq to a worker: $@";
            Ekorn::Pipeline::Workers::_write_frame($worker->{socket}, $frame)
                or croak "in_workers lost worker $worker->{pid}: $!";
            delete $job->{value};
            $worker->{busy} = $job;
            $self->{select}->add($worker->{socket});
        }
        return;
    }


    # Start the workers: each a new perl, given this one's @INC, which
    # connects back with a token only it was given, and is set up, init
    # run, before the first value goes. A failed init croaks here.
    sub _start ($self) {
        my $setup = eval { nfreeze($self->{setup}) }
            // croak "in_workers can't send its init_args to a worker: $@";
        my $listener = IO::Socket::INET->new(
            Listen    => 128, LocalAddr => '127.0.0.1',
            LocalPort => 0,   Proto     => 'tcp',
        ) or croak "in_workers can't listen for its workers: $!";
        my $port    = $listener->sockport;
        my $token   = join '', map { sprintf '%04x', int rand 65536 } 1 .. 8;
        my @command = (
            $^X, (map { "-I$_" } grep { !ref } @INC),
            '-MEkorn::Pipeline::Workers', '-e', 'Ekorn::Pipeline::Workers::_worker()',
            $port, $token,
        );
        STDOUT->flush;
        STDERR->flush;
        $self->{owner} = $$;
        my %pids;
        for (1 .. $self->{n}) {
            my $pid;
            if ($^O eq 'MSWin32') {
                $pid = system 1, @command;
                croak "in_workers couldn't start a worker: $!" if $pid <= 0;
            }
            else {
                $pid = fork // croak "in_workers couldn't start a worker: $!";
                if ($pid == 0) {
                    exec @command or POSIX::_exit(127);
                }
            }
            $pids{$pid} = 1;
            push @Ekorn::Pipeline::Workers::FORKED, $pid;
        }
        my $wait  = IO::Select->new($listener);
        my $until = time + 30;
        while (@{ $self->{workers} } < $self->{n}) {
            my $left = $until - time;
            unless ($left > 0 && $wait->can_read($left)) {
                $self->_abandon(\%pids);
                croak "in_workers' workers didn't start within 30s";
            }
            my $socket = $listener->accept or next;
            binmode $socket;
            my $hello = Ekorn::Pipeline::Workers::_read_frame($socket);
            my($said, $pid) = $hello ? @{ thaw($hello) } : ();
            unless (defined $said && $said eq $token && $pids{$pid}) {
                close $socket;
                next;
            }
            push @{ $self->{workers} }, {pid => $pid, socket => $socket};
        }
        close $listener;
        for my $worker (@{ $self->{workers} }) {
            Ekorn::Pipeline::Workers::_write_frame($worker->{socket}, $setup);
        }
        for my $worker (@{ $self->{workers} }) {
            my $frame = Ekorn::Pipeline::Workers::_read_frame($worker->{socket});
            my($ready, $error) = $frame ? @{ thaw($frame) } : (0, "it exited\n");
            next if $ready;
            my $pid = $worker->{pid};
            $self->shut_down('died');
            croak "in_workers' worker couldn't be set up: $error";
        }
        return;
    }


    sub _abandon ($self, $pids) {
        Ekorn::Pipeline::Workers::_kill(keys %$pids);
        Ekorn::Pipeline::Workers::_reap($_) for keys %$pids;
        close $_->{socket} for @{ $self->{workers} };
        @$self{qw(workers owner)} = ([], undef);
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


# A worker: a new perl, run as
#
#   perl -I... -MEkorn::Pipeline::Workers -e 'Ekorn::Pipeline::Workers::_worker()' PORT TOKEN
#
# It connects to the parent, says who it is, takes its setup, loads the
# functions it names, runs init, and says it's ready; then takes a
# value, runs the block on it, and replies, until the parent closes its
# socket; then done.
#
# The block runs inside a run of its own, made for each value, so that
# Ekorn itself gives it the parent's context, through a source, and
# ending, by calling it from a flush when the parent was ending. The
# result's number and original are set by hand, in the one variable of
# Ekorn's that isn't lexical. A stop or an error is caught around the
# block, before the inner run sees it, and sent back as it was.
sub _worker () {
    my($port, $token) = @ARGV;
    my $socket = IO::Socket::INET->new(
        PeerAddr => '127.0.0.1', PeerPort => $port,
        Proto    => 'tcp',
    ) or die "in_workers' worker couldn't connect: $!\n";
    binmode $socket;
    _write_frame($socket, Storable::nfreeze([$token, $$])) or exit 2;
    my $frame = _read_frame($socket) // exit 0;
    my $setup = Storable::thaw($frame);
    my(@state, $block, $done);
    my $ready = eval {
        $block = _resolve($setup->{block}) // die "there's no $setup->{block}\n";
        $done  = $setup->{done}
            && (_resolve($setup->{done}) // die "there's no $setup->{done}\n");
        if ($setup->{init}) {
            my $init = _resolve($setup->{init}) // die "there's no $setup->{init}\n";
            @state = $init->(@{ $setup->{init_args} });
        }
        1;
    };
    _write_frame($socket, Storable::nfreeze($ready ? [1] : [0, "$@"])) or exit 2;
    exit 0 unless $ready;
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
    while (defined(my $job = _read_frame($socket))) {
        (my $seq, $value, $where) = @{ Storable::thaw($job) };
        ($kind, $payload) = (err => "in_workers' worker ran nothing for value #$seq\n");
        $run->iterator($source)->all;
        my $reply
            = eval { Storable::nfreeze([$seq, $kind, $payload]) }
            // Storable::nfreeze([
                $seq, err => "in_workers can't send back the results of value #$seq: $@",
            ]);
        _write_frame($socket, $reply) or last;
    }
    $done->(@state) if $done;
    STDOUT->flush;
    STDERR->flush;
    exit 0;
}


sub _write_frame ($fh, $frame) {
    my $data = pack('N', length $frame) . $frame;
    while (length $data) {
        my $wrote = syswrite $fh, $data;
        return 0 unless $wrote;
        substr $data, 0, $wrote, '';
    }
    return 1;
}


sub _read_exactly ($fh, $length) {
    my $data = '';
    while (length $data < $length) {
        my $read = sysread $fh, $data, $length - length $data, length $data;
        return undef unless $read;    ## no critic (Subroutines::ProhibitExplicitReturnUndef)
    }
    return $data;
}


sub _read_frame ($fh) {
    my $header = _read_exactly($fh, 4) // return undef;    ## no critic (Subroutines::ProhibitExplicitReturnUndef)
    return _read_exactly($fh, unpack 'N', $header);
}

1;
