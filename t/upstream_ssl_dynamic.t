#!/usr/bin/perl

# TLS values can be looked up by name after the stream peer is released.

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
    stream[_-]lua ngx_stream_extra_variables_module/)->has_daemon('openssl')
    ->plan(2);
my $d = $t->testdir();
$t->write_file_expand('nginx.conf', <<'EOF');
%%TEST_GLOBALS%%
daemon off;
events {}
stream {
    %%TEST_GLOBALS_STREAM%%
    server {
        listen 127.0.0.1:8080;
        proxy_pass 127.0.0.1:8443;
        proxy_ssl on;
        proxy_ssl_protocols TLSv1.2;
        proxy_ssl_name origin.test;
        proxy_ssl_server_name on;
        proxy_ssl_trusted_certificate cert.pem;
        proxy_ssl_verify on;
        log_by_lua_block {
            local values = {}
            for i, field in ipairs({"server_name", "session_reused", "protocol",
                                    "verify", "cipher"}) do
                values[i] = ngx.var["upstream_ssl_" .. field] or "-"
            end
            ngx.log(ngx.WARN, "upstream TLS: ", table.concat(values, "|"))
        }
    }
    server {
        listen 127.0.0.1:8443 ssl;
        ssl_certificate cert.pem;
        ssl_certificate_key key.pem;
        return backend;
    }
}
EOF
$t->write_file('openssl.conf', "[req]\ndistinguished_name = dn\n[dn]\n");
system('openssl req -x509 -newkey rsa:2048 -nodes -days 2 '
    . "-config $d/openssl.conf -subj /CN=origin.test -out $d/cert.pem "
    . "-keyout $d/key.pem >>$d/openssl.out 2>&1") == 0 or die "openssl: $?";

$t->run();
is(stream('127.0.0.1:' . port(8080))->read(), 'backend', 'TLS upstream');
$t->stop();
like($t->read_file('error.log'),
    qr/upstream TLS: origin\.test\|\.\|TLSv1\.2\|SUCCESS\|[A-Z0-9_-]+/,
    'dynamic lookup of all five values in the log phase');
