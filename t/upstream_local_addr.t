#!/usr/bin/perl

# Upstream endpoints belong to attempts and survive peer release.

use warnings;
use strict;
use Test::More;
use Socket qw/AF_INET6 SOCK_STREAM inet_pton pack_sockaddr_in6/;

BEGIN { use FindBin; chdir($FindBin::Bin); }
use Test::Nginx;
use Test::Nginx::Stream qw/ stream dgram /;

plan(skip_all => 'requires upstream state patch')
    if defined $ENV{TEST_NGINX_UPSTREAM_TIMING} && !$ENV{TEST_NGINX_UPSTREAM_TIMING};

my $t = Test::Nginx->new()->has(qw/stream stream_return
    ngx_stream_extra_variables_module/)->plan(10);
my $sock;
my $ipv6 = socket($sock, AF_INET6, SOCK_STREAM, 0)
    && bind($sock, pack_sockaddr_in6(0, inet_pton(AF_INET6, '::1')));
close $sock if $ipv6;
my $config = <<'EOF';
%%TEST_GLOBALS%%
daemon off;
events {}
stream {
    %%TEST_GLOBALS_STREAM%%
    log_format local '$upstream_local_addr|$upstream_last_local_addr';
    log_format peer '$remote_addr:$remote_port';
    IPV6_PROXY
    IPV6_ORIGIN
    upstream retry {
        server unix:%%TESTDIR%%/missing.sock;
        server 127.0.0.1:8443 backup;
    }
    server {
        listen 127.0.0.1:8080;
        access_log %%TESTDIR%%/retry.log local;
        proxy_pass retry;
    }
    server {
        listen 127.0.0.1:8081;
        access_log %%TESTDIR%%/none.log local;
        return local;
    }
    server {
        listen 127.0.0.1:%%PORT_8082_UDP%% udp;
        access_log %%TESTDIR%%/udp.log local;
        proxy_responses 1;
        proxy_pass 127.0.0.1:%%PORT_8444_UDP%%;
    }
    server {
        listen 127.0.0.1:8443;
        access_log %%TESTDIR%%/tcp-peer.log peer;
        return tcp;
    }
    server {
        listen 127.0.0.1:%%PORT_8444_UDP%% udp;
        access_log %%TESTDIR%%/udp-peer.log peer;
        return udp;
    }
}
EOF
my $origin = $ipv6 ? 'server { listen [::1]:%%PORT_8446%%; return "[$remote_addr]:$remote_port"; }' : '';
my $proxy = $ipv6 ? 'server { listen 127.0.0.1:8083; access_log %%TESTDIR%%/v6.log local; proxy_pass [::1]:%%PORT_8446%%; }' : '';
$config =~ s/IPV6_ORIGIN/$origin/;
$config =~ s/IPV6_PROXY/$proxy/;
$t->write_file_expand('nginx.conf', $config);
$t->run();
is(stream('127.0.0.1:' . port(8080))->read(), 'tcp', 'fallback to TCP');
is(stream('127.0.0.1:' . port(8081))->read(), 'local', 'local response');
is(dgram('127.0.0.1:' . port(8082))->io('request'), 'udp', 'UDP response');
my $v6 = stream('127.0.0.1:' . port(8083))->read() if $ipv6;
$t->stop();
my $tcp = $t->read_file('tcp-peer.log');
my $udp = $t->read_file('udp-peer.log');
chomp($tcp, $udp);
like($tcp, qr/^127\.0\.0\.1:[1-9]\d*$/, 'TCP origin observed IP and port');
like($udp, qr/^127\.0\.0\.1:[1-9]\d*$/, 'UDP origin observed IP and port');
is($t->read_file('retry.log'), "-, $tcp|$tcp\n", 'failed UNIX attempt retains its position');
is($t->read_file('udp.log'), "$udp|$udp\n", 'local UDP endpoint matches origin');
is($t->read_file('none.log'), "-|-\n", 'no upstream');
SKIP: {
    skip 'IPv6 loopback unavailable', 2 unless $ipv6;
    like($v6, qr/^\[::1\]:[1-9]\d*$/, 'IPv6 origin returned its peer');
    is($t->read_file('v6.log'), "$v6|$v6\n", 'IPv6 uses [address]:port');
}
