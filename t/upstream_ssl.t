#!/usr/bin/perl

# Upstream TLS variables remain available after the peer connection closes.

use warnings;
use strict;
use Test::More;

BEGIN { use FindBin; chdir($FindBin::Bin); }
use Test::Nginx;
use Test::Nginx::Stream qw/ stream /;

plan(skip_all => 'requires upstream TLS variables core patch')
    if defined $ENV{TEST_NGINX_UPSTREAM_SSL_VARIABLES}
        && !$ENV{TEST_NGINX_UPSTREAM_SSL_VARIABLES};

my $t = Test::Nginx->new()->has(qw/stream stream_ssl stream_return
    ngx_stream_extra_variables_module/)->has_daemon('openssl')->plan(23);
my $d = $t->testdir();
$t->write_file_expand('nginx.conf', <<'EOF');
%%TEST_GLOBALS%%
daemon off;
events {}
stream {
    %%TEST_GLOBALS_STREAM%%
    log_format tls '$upstream_ssl_server_name|'
                   '$upstream_ssl_session_reused|$upstream_ssl_protocol|'
                   '$upstream_ssl_verify|$upstream_ssl_cipher';
    proxy_ssl_name tls.test;
    proxy_ssl_server_name on;
    proxy_ssl_protocols TLSv1.2;
    proxy_ssl_session_reuse off;
    proxy_ssl_trusted_certificate cert.pem;
    server {
        listen 127.0.0.1:8080;
        access_log %%TESTDIR%%/verified.log tls;
        proxy_ssl on;
        proxy_ssl_verify on;
        proxy_pass 127.0.0.1:8443;
    }
    server {
        listen 127.0.0.1:8081;
        access_log %%TESTDIR%%/unverified.log tls;
        proxy_ssl on;
        proxy_pass 127.0.0.1:8443;
    }
    server {
        listen 127.0.0.1:8082;
        access_log %%TESTDIR%%/nosni.log tls;
        proxy_ssl on;
        proxy_ssl_server_name off;
        proxy_pass 127.0.0.1:8443;
    }
    server {
        listen 127.0.0.1:8083;
        access_log %%TESTDIR%%/mismatch.log tls;
        proxy_ssl on;
        proxy_ssl_verify on;
        proxy_ssl_name mismatch.test;
        proxy_pass 127.0.0.1:8443;
    }
    server {
        listen 127.0.0.1:8084;
        access_log %%TESTDIR%%/plain.log tls;
        proxy_pass 127.0.0.1:8444;
    }
    server {
        listen 127.0.0.1:8085;
        access_log %%TESTDIR%%/failed.log tls;
        proxy_ssl on;
        proxy_pass 127.0.0.1:8444;
    }
    upstream reusable {
        server 127.0.0.1:8443;
    }
    server {
        listen 127.0.0.1:8087;
        access_log %%TESTDIR%%/reuse.log tls;
        proxy_ssl on;
        proxy_ssl_session_reuse on;
        proxy_pass reusable;
    }
    server {
        listen 127.0.0.1:8088;
        access_log %%TESTDIR%%/reuse-nosni.log tls;
        proxy_ssl on;
        proxy_ssl_server_name off;
        proxy_ssl_session_reuse on;
        proxy_pass reusable;
    }
    server {
        listen 127.0.0.1:8089;
        access_log %%TESTDIR%%/reuse-renamed.log tls;
        proxy_ssl on;
        proxy_ssl_name changed.test;
        proxy_ssl_session_reuse on;
        proxy_pass reusable;
    }
    server {
        listen 127.0.0.1:8090;
        access_log %%TESTDIR%%/untrusted.log tls;
        proxy_ssl on;
        proxy_ssl_verify on;
        proxy_ssl_trusted_certificate untrusted.pem;
        proxy_pass 127.0.0.1:8443;
    }
    upstream retry {
        server 127.0.0.1:8443;
        server 127.0.0.1:8445 backup;
    }
    server {
        listen 127.0.0.1:8086;
        access_log %%TESTDIR%%/retry.log tls;
        proxy_ssl on;
        proxy_ssl_verify on;
        proxy_ssl_name mismatch.test;
        proxy_pass retry;
    }
    server {
        listen 127.0.0.1:8443 ssl;
        ssl_certificate cert.pem;
        ssl_certificate_key key.pem;
        return backend;
    }
    server {
        listen 127.0.0.1:8444;
        return plaintext;
    }
}
EOF
$t->write_file('openssl.conf', "[req]\ndistinguished_name = dn\n[dn]\n");
system('openssl req -x509 -newkey rsa:2048 -nodes -days 2 '
    . "-config $d/openssl.conf -subj /CN=tls.test -out $d/cert.pem "
    . "-keyout $d/key.pem >>$d/openssl.out 2>&1") == 0 or die "openssl: $?";
system('openssl req -x509 -newkey rsa:2048 -nodes -days 2 '
    . "-config $d/openssl.conf -subj /CN=other.test -out $d/untrusted.pem "
    . "-keyout $d/untrusted.key >>$d/openssl.out 2>&1") == 0
    or die "openssl: $?";
$t->run();

for my $p (8080 .. 8086) {
    is(stream('127.0.0.1:' . port($p))->read(),
        $p == 8084 ? 'plaintext' : $p <= 8082 ? 'backend' : '',
        "upstream response $p");
}
for (1 .. 2) {
    is(stream('127.0.0.1:' . port(8087))->read(), 'backend',
        "session reuse response $_");
}
is(stream('127.0.0.1:' . port(8088))->read(), 'backend',
    'session resumption with SNI disabled');
is(stream('127.0.0.1:' . port(8089))->read(), 'backend',
    'new SNI name after session resumption');
is(stream('127.0.0.1:' . port(8090))->read(), '',
    'untrusted upstream certificate');
$t->stop();

like($t->read_file('verified.log'),
    qr/^tls\.test\|\.\|TLSv1\.2\|SUCCESS\|[^|\s]+$/m,
    'verified TLS values survive connection closure');
like($t->read_file('unverified.log'),
    qr/^tls\.test\|\.\|TLSv1\.2\|NONE\|[^|\s]+$/m,
    'verification disabled is not reported as success');
like($t->read_file('nosni.log'),
    qr/^-\|\.\|TLSv1\.2\|NONE\|[^|\s]+$/m,
    'SNI off does not report configured name');
like($t->read_file('mismatch.log'),
    qr/^mismatch\.test\|\.\|TLSv1\.2\|FAILED:hostname mismatch\|[^|\s]+$/m,
    'hostname verification failure');
like($t->read_file('plain.log'), qr/^-\|-\|-\|-\|-$/m,
    'plaintext upstream has no TLS values');
like($t->read_file('failed.log'), qr/^tls\.test\|-\|-\|-\|-$/m,
    'failed handshake has no negotiated TLS values');
like($t->read_file('retry.log'), qr/^-\|-\|-\|-\|-$/m,
    'failed last attempt does not expose previous TLS connection');

like($t->read_file('reuse.log'),
    qr/^tls\.test\|\.\|TLSv1\.2\|NONE\|[^|\s]+\ntls\.test\|r\|TLSv1\.2\|NONE\|[^|\s]+$/m,
    'session reuse is reported from the actual handshake');

like($t->read_file('reuse-nosni.log'),
    qr/^-\|r\|TLSv1\.2\|NONE\|[^|\s]+$/m,
    'disabled SNI does not report the resumed session name');
like($t->read_file('reuse-renamed.log'),
    qr/^changed\.test\|r\|TLSv1\.2\|NONE\|[^|\s]+$/m,
    'SNI reports the name set for the new ClientHello');

like($t->read_file('untrusted.log'),
    qr/^tls\.test\|\.\|TLSv1\.2\|FAILED:self-signed certificate\|[^|\s]+$/m,
    'chain validation failure preserves the native verification reason');
