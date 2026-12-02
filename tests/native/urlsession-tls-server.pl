use strict;
use warnings;
use IO::Socket::INET;
use POSIX qw(WNOHANG);
my ($certificate,$key,$version,$redirect)=@ARGV;
die "owned fixture paths required" unless $certificate =~ m{^/prefix/private/var/pomlet-tests/owned-tls-[A-Za-z0-9_-]+/certificate.pem$} && $key =~ m{^/prefix/private/var/pomlet-tests/owned-tls-[A-Za-z0-9_-]+/key.pem$};
die "unsupported fixture version" unless $version eq 'tls1_1' || $version eq 'tls1_2';
my $reservation=IO::Socket::INET->new(LocalAddr=>'127.0.0.1',LocalPort=>0,Listen=>1,ReuseAddr=>1) or die "reserve";
my $port=$reservation->sockport();close($reservation);
my $http=$redirect ? IO::Socket::INET->new(LocalAddr=>'127.0.0.1',LocalPort=>0,Listen=>1,ReuseAddr=>1) : undef;
my $http_port=$http ? $http->sockport() : 0;
my $tls_pid=fork();die "fork" unless defined $tls_pid;
if (!$tls_pid) {
 close($http) if $http;
 open(STDOUT,'>','/dev/null') or die "stdout";
 exec('/usr/bin/openssl','s_server','-accept',"127.0.0.1:$port",'-cert',$certificate,'-key',$key,"-$version",'-cipher','DEFAULT:@SECLEVEL=0','-brief','-www','-naccept','1');
 die "exec";
}
my $http_pid;
if ($http) {
 $http_pid=fork();die "fork" unless defined $http_pid;
 if (!$http_pid) {
  my $client=$http->accept();
  if ($client) {my $request;sysread($client,$request,4096);print $client "HTTP/1.1 302 Found\r\nLocation: https://127.0.0.1:$port/owned\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";close($client);}
  exit(0);
 }
 close($http);
}
my $ready=0;
for (1..80) {
 open(my $tcp,'<','/proc/net/tcp') or die "tcp";
 while (my $line=<$tcp>) {if ($line =~ /^\s*\d+:\s+[0-9A-F]+:([0-9A-F]+)\s+\S+\s+0A\s/ && hex($1)==$port) {$ready=1;last;}}
 close($tcp);last if $ready;select(undef,undef,undef,.05);
}
$|=1;
print '{"ready":'.($ready?1:0).',"tls_port":'.$port.',"http_port":'.$http_port."}\n";
my $stop=<STDIN>;
for my $child (grep {defined $_} ($tls_pid,$http_pid)) {kill('TERM',$child);waitpid($child,0);}
