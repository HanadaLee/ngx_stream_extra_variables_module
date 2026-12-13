# ngx_stream_extra_variables_module

A collection of extra variables for NGINX stream module. Used to meet logging or other needs.

Variables marked with * require additional core support. The bundled patch provides upstream timing, local endpoints, and TLS variables; upstream status requires separate core support.

## Embedded Variables

### \$dollar
A literal dollar sign.

### \$sec
Current time in seconds.

### \$hextime
Current time in hexadecimal.

### \$connection_established_msec
Connection established timestamp in seconds with millisecond resolution.

### \$session_created_msec
Session created timestamp in seconds with millisecond resolution.

### \$hostname_uppercase
Uppercase host name.

### \$hostname_lowercase
Lowercase host name.

### \$time_rfc1123
Local time in the RFC 1123 format. The time format is consistent with the HTTP `Date` header.

### \$upstream_last_addr
Keeps the IP address and port, or the path to the UNIX-domain socket of the latest upstream server.

### \$upstream_local_addr *
Local IP address and port used for each upstream connection attempt, in the same order as `$upstream_addr`. IPv6 addresses are enclosed in brackets. Commas separate attempts. A missing IP endpoint is shown as `-` in a list.

### \$upstream_last_local_addr *
Local IP address and port of the latest upstream attempt. Empty if no IP endpoint was assigned or the upstream uses a UNIX-domain socket.

### \$upstream_tries
Number of upstream connection attempts. Returns `0` if no attempts were made.

### \$upstream_last_status *
Keeps status code of the response obtained from the latest upstream server.

### \$upstream_start_msec *
Keeps timestamps of upstream starts; the time is kept in seconds with millisecond resolution. Times of several responses are separated by commas and colons like addresses in the `$upstream_addr` variable.

### \$upstream_last_start_msec *
Keeps timestamp of the latest upstream start; the time is kept in seconds with millisecond resolution.

### \$upstream_connected_msec *
Keeps timestamps of upstream connections established; the time is kept in seconds with millisecond resolution. Times of several responses are separated by commas and colons like addresses in the `$upstream_addr` variable.

### \$upstream_last_connected_msec *
Keeps timestamp of the latest upstream connection established; the time is kept in seconds with millisecond resolution.

### \$upstream_first_byte_msec *
Keeps timestamps of the first byte received from upstream; the time is kept in seconds with millisecond resolution. Times of several responses are separated by commas and colons like addresses in the `$upstream_addr` variable.

### \$upstream_last_first_byte_msec *
Keeps timestamp of the first byte received from the latest upstream server; the time is kept in seconds with millisecond resolution.

### \$upstream_end_msec *
Keeps timestamps of upstream response end or abnormal interruption; the time is kept in seconds with millisecond resolution. Times of several responses are separated by commas and colons like addresses in the `$upstream_addr` variable.

### \$upstream_last_end_msec *
Keeps timestamp of the latest upstream response end or abnormal interruption; the time is kept in seconds with millisecond resolution.

### \$upstream_last_connect_time
Keeps time spent on establishing a connection with the upstream server; the time is kept in seconds with millisecond resolution. In case of SSL, includes time spent on handshake.

### \$upstream_last_first_byte_time
Keeps time spent on receiving the first byte from the latest upstream server; the time is kept in seconds with millisecond resolution.

### \$upstream_last_session_time
Keeps time spent on the session with the latest upstream server; the time is kept in seconds with millisecond resolution.

### \$upstream_last_bytes_received
Number of bytes received from the latest upstream server.

### \$upstream_last_bytes_sent
Number of bytes sent to the latest upstream server.

### \$upstream_total_bytes_received
Total number of bytes received from all upstream servers across all connection attempts.

### \$upstream_total_bytes_sent
Total number of bytes sent to all upstream servers across all connection attempts.

### \$upstream_ssl_server_name *
Server name sent in the latest upstream TLS connection's SNI extension. Empty if SNI was not sent.

### \$upstream_ssl_session_reused *
`r` if the latest upstream TLS handshake reused a session; `.` otherwise.

### \$upstream_ssl_protocol *
Protocol of the latest completed upstream TLS handshake.

### \$upstream_ssl_verify *
Result of native upstream certificate verification: `SUCCESS`, `FAILED:reason`, or `NONE` when `proxy_ssl_verify` is disabled. Includes certificate name verification.

### \$upstream_ssl_cipher *
Cipher of the latest completed upstream TLS handshake.

The upstream TLS variables describe the current connection attempt, or its saved values after the connection closes. A later attempt replaces earlier values, including when the later attempt uses plaintext or fails. Variables other than the server name are empty before the TLS handshake completes.

## Variables related to time-spent measurement

The following timestamp calculation logic can be used with `$msec`. The variables calculated using `$msec` have accurate values only when used in the access logs. Their values may not be accurate if used outside the log phase.

- \$session_time = \$msec - \$session_created_msec
- \$upstream_last_connect_time = \$upstream_last_connected_msec - \$upstream_last_start_msec
- \$upstream_last_first_byte_time = \$upstream_last_first_byte_msec - \$upstream_last_start_msec
- \$upstream_last_session_time = \$upstream_last_end_msec - \$upstream_last_start_msec

# Author

Jonathan Kolb
Hanada im@hanada.info

# License

This Nginx module is licensed under [BSD 2-Clause License](LICENSE).

## Installation

Build with `--with-stream` and `--add-module`. Dynamic modules and a dynamic Stream subsystem are not supported.

For upstream timing, local endpoints, and TLS variables, apply the bundled patches to nginx 1.31.8 before building:

```sh
bash /path/to/ngx_stream_extra_variables_module/util/apply-nginx-patches.sh /path/to/nginx
cd /path/to/nginx
./configure --with-stream --add-module=/path/to/ngx_stream_extra_variables_module
make
```
