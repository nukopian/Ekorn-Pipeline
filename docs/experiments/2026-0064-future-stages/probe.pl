use v5.36;

# Real HTTP through in_futures: a local server, forking a child per
# connection, answering each request after a delay; then what the stage
# costs a value.

use Future::AsyncAwait;
use HTTP::Daemon;
use HTTP::Response;
use IO::Async::Loop;
use Net::Async::HTTP;
use POSIX       ();
use Time::HiRes qw(time sleep);

use Ekorn::Pipeline;
use Ekorn::Pipeline::Futures qw(in_futures in_futures_any);

my $server
    = HTTP::Daemon->new(LocalAddr => '127.0.0.1', ReuseAddr => 1, Listen => 128)
    or die "server: $!";
my $base = $server->url;
$SIG{CHLD} = 'IGNORE';
my $server_pid = fork // die "fork: $!";
if (!$server_pid) {
    while (my $c = $server->accept) {
        my $pid = fork // die "fork: $!";
        if ($pid) { close $c; next }
        while (my $r = $c->get_request) {
            my($ms) = $r->uri->query =~ m( ms = (\d+) )x;
            sleep(($ms // 0) / 1000);
            $c->send_response(
                HTTP::Response->new(
                    200, 'OK', ['Content-Type' => 'text/plain'], 'page ' . $r->uri->path));
        }
        POSIX::_exit(0);
    }
    POSIX::_exit(0);
}
close $server;

my $loop = IO::Async::Loop->new;
my @urls = map { "${base}page/$_?ms=100" } 1 .. 40;


sub fetch_all ($label, $n, %http) {
    my $http = Net::Async::HTTP->new(%http);
    $loop->add($http);
    my $start = time;
    my @got   = Ekorn::Pipeline->new(in_futures(
        $n,
        async sub ($url) {
            my $res = await $http->GET($url);
            return $res->content;
        },
    ))->(@urls);
    printf "%-48s %5.2f s  %d pages, first '%s', last '%s'\n", $label,
        time - $start, scalar @got, $got[0], $got[-1];
    $loop->remove($http);
}

say "40 requests of 100 ms, to one local server:";
fetch_all('n = 1', 1, max_connections_per_host => 0);
fetch_all('n = 20, Net::Async::HTTP as it comes', 20);
fetch_all('n = 20, max_connections_per_host => 0', 20,
    max_connections_per_host => 0);
fetch_all('n = 40, max_connections_per_host => 0', 40,
    max_connections_per_host => 0);
kill 'TERM', $server_pid;

# What the stage costs a value, with Futures already done.
my @values = 1 .. 100_000;
my($start, $took);
$start = time;
Ekorn::Pipeline->new(sub { $_ + 1 })->(@values);
my $map = time - $start;
$start = time;
Ekorn::Pipeline->new(in_futures(10, sub ($x) { Future->done($x + 1) }))
    ->(@values);
$took = time - $start;
printf
    "\nthe stage, Futures already done: %.1f us a value, against %.2f us for a map\n",
    1e6 * ($took - $map) / @values, 1e6 * $map / @values;
$start = time;
Ekorn::Pipeline->new(
    in_futures(
        10, async sub ($x) { await $loop->delay_future(after => 0); $x + 1 })
)->(@values[0 .. 9_999]);
$took = time - $start;
printf "an async sub awaiting the loop once: %.1f us a value\n",
    1e6 * $took / 10_000;
