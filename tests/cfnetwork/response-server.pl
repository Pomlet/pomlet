use strict;
use warnings;
use IO::Socket::INET;

$| = 1;
$SIG{PIPE} = 'IGNORE';
my $directory = shift;
my $server = IO::Socket::INET->new(LocalAddr => '127.0.0.1', LocalPort => 0,
    Listen => 4, ReuseAddr => 1) or die "fixture listen: $!";
print "$$ ", $server->sockport, "\n";

sub contents {
    open my $file, '<:raw', shift or die "fixture file: $!";
    local $/;
    return <$file>;
}

while (my $client = $server->accept) {
    $client->autoflush(1);
    my $request = <$client> // '';
    my ($name) = $request =~ m{^GET /([a-z-]+) HTTP/1\.[01]};
    while (my $header = <$client>) { last if $header =~ /^\r?\n$/; }
    if (defined($name) && -f "$directory/$name.headers") {
        print $client contents("$directory/$name.headers");
        my $body = contents("$directory/$name.body");
        my $offset = 0;
        while ($offset < length($body)) {
            my $size = $name eq 'gzip-bytewise' ? 1 : length($body) - $offset;
            my $sent = syswrite($client, $body, $size, $offset);
            last unless defined($sent) && $sent > 0;
            $offset += $sent;
            select(undef, undef, undef, 0.003) if $name eq 'gzip-bytewise';
        }
    }
    close $client;
}
