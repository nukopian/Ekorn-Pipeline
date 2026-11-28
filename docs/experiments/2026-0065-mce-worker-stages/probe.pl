use v5.36;

# The speed-up for work that waits, and what the stage costs a value,
# as 2026-0059's fork prototype measured them.

use Time::HiRes qw(time sleep);
use Ekorn::Pipeline;
use Ekorn::Pipeline::Workers qw(in_workers);

say '32 jobs of 100 ms:';
for my $n (1, 2, 4, 8, 16) {
    my $start = time;
    Ekorn::Pipeline->new(in_workers($n, sub ($x) { sleep 0.1; $x }))->(1 .. 32);
    printf "  %2d workers: %.2f s\n", $n, time - $start;
}

my @values = 1 .. 20_000;
my $start  = time;
Ekorn::Pipeline->new(in_workers(4, sub ($x) { $x + 1 }))->(@values);
my $took = time - $start;
printf "\nthe stage, a block doing nothing, 4 workers: %.1f us a value\n",
    1e6 * $took / @values;
$start = time;
Ekorn::Pipeline->new(in_workers(4, sub ($x) { $x + 1 }))->(1);
printf "a run of one value, starting and ending 4 workers: %.0f ms\n",
    1e3 * (time - $start);
