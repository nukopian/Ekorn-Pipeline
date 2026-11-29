# 2026-0066. Net::Async::HTTP's connections, reported upstream

**Status:** not started; Iain sends the report

**Decisions:** none yet.

**Origin:** roadmap, added 2026-11-29, from 2026-0064's how-to, whose
first HTTP recipe found that Net::Async::HTTP leaves a request waiting
for a busy connection (Ekorn-Pipeline-Futures
9a2be0d3f6d83e554bc562574e3320e22a71226e).

## Background

Writing chapter 2 of Ekorn-Pipeline-Futures' how-to, four requests
that a server answers after one second each, sent at once through
Net::Async::HTTP 0.50 with `max_connections_per_host => 0`, as D5 of
2026-0064 recommends, took 2 seconds, not 1. With 8 or 16 it was
still 2: one extra round, whatever the number. `pipeline => 0` and
`max_in_flight => 1` made no difference. Against Net::Async::HTTP's
own default, one connection to a host, the same four took 4 seconds
from a server answering a connection's requests one at a time, as
D5 warns. `Future->wait_all` on four GETs, with no Ekorn at all, gives
the same, so the stage isn't the cause; nor is the server, as a
Mojolicious daemon in its own process gives the same as
Net::Async::HTTP::Server. Mojo::UserAgent, for comparison, took 1.0
second every run. `t/20-http.t` passes regardless: it sends forty
requests of 100 ms, which one extra round barely changes.

The cause, as far as the code shows:
`Net::Async::HTTP::Connection::ready` gives a free connection to the
first request in the ready queue and cancels that request's own
connection attempt. Right when a busy connection frees up, it's wrong
when new connections finish connecting out of order: each takes the
request ahead of its own and cancels the attempt made for it, still
connecting, so the last request is left without one. Cancelling only
when no other request is waiting fixes it: 1.0 second and four
connections, every run, with pipelining on or off, against both
servers. Net::Async::HTTP's own tests haven't been run with the fix:
running code downloaded from CPAN needs Iain's say.

The `cancel` came in with 0.37, of 2014-12-13, whose Changes say "Cancel
pending connect Futures if pipelining means an existing connection can
be reused; handles failures better (RT99142)", so every release since,
to 0.50, has it. 0.36's `ready` cancels nothing, as the first, looser
fix tried here, which also gave 1.0 second, but opens a connection that
an existing one made unneeded. The fix below keeps the cancel for that
case, when no other request is waiting, which `t/90rt99142.t`, 0.37's
test of it, should show still holds. An older release is no way round:
0.36 is of 2014, without 0.37's other fixes, and hasn't been tried.

Measured on macOS with Perl 5.36.3, Net::Async::HTTP 0.50 (the newest,
of 2024-10-22), Net::Async::HTTP::Server 0.15, IO::Async 0.805 and
Future 0.54, in the `perl-5.36.3@ekorn-pipeline-futures` library.

## The plan

**What:** Iain sends the report below to Net::Async::HTTP's author.
Its distribution names no bug tracker, so it goes to CPAN's RT,
https://rt.cpan.org/Dist/Display.html?Name=Net-Async-HTTP, or by mail
to its queue's address, `bug-Net-Async-HTTP` at `rt.cpan.org`. Once a
release fixes it, Ekorn-Pipeline-Futures' how-to gets recipes for
Net::Async::HTTP, the aside saying why chapter 2 uses Mojo::UserAgent
goes, and its `cpanfile` asks for the fixed version on develop.

**Why:** Net::Async::HTTP is the IO::Async world's HTTP client, and
until it's fixed the how-to can't show it doing what the stage
promises, without a patch the reader must apply and remember to
remove.

**Steps:**

1. Optionally, run Net::Async::HTTP 0.50's own tests with the fix, to
   say so in the report. From a fresh copy of the release, in a folder
   of its own:

   ```sh
   mkdir -p /tmp/nah-0.50 && cd /tmp/nah-0.50 && curl -sSfLO https://cpan.metacpan.org/authors/id/P/PE/PEVANS/Net-Async-HTTP-0.50.tar.gz && tar -xzf Net-Async-HTTP-0.50.tar.gz && cd Net-Async-HTTP-0.50 && perlbrew exec --with perl-5.36.3@ekorn-pipeline-futures prove -l t
   ```

   then save the diff below as `/tmp/nah-0.50/ready.diff`, and:

   ```sh
   cd /tmp/nah-0.50/Net-Async-HTTP-0.50 && patch -p1 < ../ready.diff && perlbrew exec --with perl-5.36.3@ekorn-pipeline-futures prove -l t
   ```

   If both pass, the report's "I haven't run the distribution's own
   tests with it" becomes "Its own tests pass with it, `t/90rt99142.t`
   included". If `t/90rt99142.t` fails, the fix undoes 0.37's, and the
   report should say so, rather than offer it.
2. Iain sends the report, and this record gets its ticket's number.
3. When a release fixes it: the how-to's Net::Async::HTTP recipes, as
   chapter 2's Mojo::UserAgent ones; the aside removed; `cpanfile`'s
   develop requirement raised to the fixed version; and a test in
   `t/20-http.t` of four slow requests, each on a connection of its
   own, which fails with 0.50.

**Done when:** the fixed release is in the how-to, or the report has
gone unanswered long enough that Iain drops it.

## The report

The subject:

```text
max_connections_per_host => 0: a request can wait for a busy connection, its own connection attempt cancelled
```

The body, as it would be pasted; save the script as `repro.pl`:

Net::Async::HTTP 0.50, IO::Async 0.805, Future 0.54,
Net::Async::HTTP::Server 0.15, Perl 5.36.3, macOS.

With `max_connections_per_host => 0`, I'd expect several requests
started together to each get a connection of their own. Usually one
or two don't: they wait for a connection that's already in use, so a
batch of slow requests takes one round longer than it should. Four
requests, each answered after one second, take 2 seconds, not 1, on
two or three connections, not four. With 8 or 16 it's still 2 seconds.
`pipeline => 0` makes no difference.

#### To reproduce

The script below starts a Net::Async::HTTP::Server that answers each
request after one second, then sends four GETs at once. It prints:

```
max_connections_per_host 0:                   2.0 s, 3 connections used
max_connections_per_host 0 pipeline 0:        2.0 s, 3 connections used
```

The same happens against another server, a Mojolicious daemon in its
own process, so it isn't the test server.

```perl
#!/usr/bin/env perl
use strict;
use warnings;

# Four requests, each answered after one second, sent at once with
# max_connections_per_host => 0. Expected: about 1 s. Got: about 2 s,
# as one request waits for a connection already in use.

use Future;
use HTTP::Response;
use IO::Async::Loop;
use Net::Async::HTTP;
use Net::Async::HTTP::Server;
use Time::HiRes qw(time);

my $loop = IO::Async::Loop->new;
my %connection_of;

my $server = Net::Async::HTTP::Server->new(
    on_request => sub {
        my ($server, $request) = @_;
        $connection_of{ $request->path } = 0 + $request->{conn};
        $loop->delay_future(after => 1)->on_done(sub {
            my $response = HTTP::Response->new(200);
            $response->content('ok');
            $response->content_length(2);
            $request->respond($response);
        })->retain;
    },
);
$loop->add($server);
$server->listen(
    addr      => {family => 'inet', socktype => 'stream', ip => '127.0.0.1', port => 0},
    queuesize => 128,
)->get;
my $base = sprintf 'http://127.0.0.1:%d', $server->read_handle->sockport;

for my $options ([max_connections_per_host => 0], [max_connections_per_host => 0, pipeline => 0]) {
    my $http = Net::Async::HTTP->new(@$options);
    $loop->add($http);
    %connection_of = ();
    my $started = time;
    Future->wait_all(map { $http->GET("$base/$_") } 1 .. 4)->get;
    my %connections = map { $_ => 1 } values %connection_of;
    printf "%-45s %.1f s, %d connections used\n", "@$options:", time - $started,
        scalar keys %connections;
    $loop->remove($http);
}
```

#### What I think happens

`Net::Async::HTTP::Connection::ready` gives the connection to the first
request waiting in the ready queue, and cancels that request's own
connection attempt:

```perl
$ready->connecting and $ready->connecting->cancel;
```

That's right when an existing connection frees up: the attempt isn't
needed any more, which is what 0.37 added it for (RT99142). But when several new connections finish connecting
out of order, the first to finish takes the first request in the
queue, and cancels the attempt made for it, which is still connecting.
Each later connection does the same, and the last request is left with
no connection of its own, waiting for one to finish its request.

#### A possible fix

Cancel the attempt only when no other request is waiting, as it could
still serve one, which keeps 0.37's cancel for the case it was added
for:

```diff
--- a/lib/Net/Async/HTTP/Connection.pm
+++ b/lib/Net/Async/HTTP/Connection.pm
@@ -113,7 +113,7 @@
          my $f = $ready->future;
          next if $f->is_cancelled;
 
-         $ready->connecting and $ready->connecting->cancel;
+         $ready->connecting and !@$queue and $ready->connecting->cancel;
 
          $f->done( $self );
       }
@@ -125,7 +125,7 @@
          my $f = $ready->future;
          next if $f->is_cancelled;
 
-         $ready->connecting and $ready->connecting->cancel;
+         $ready->connecting and !@$queue and $ready->connecting->cancel;
 
          $f->done( $self );
          last;
```

With it, the script prints 1.0 s and 4 connections, every run, with
pipelining on or off; so does the Mojolicious server. I haven't run the
distribution's own tests with it.

Thank you for Net::Async::HTTP.

## What happened

Nothing yet.
