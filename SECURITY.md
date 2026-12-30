# Security

**Reporting:** use "Report a vulnerability" on this repository's Security tab. That stays private
until there is a fix. Please do not open a public issue.

**Supported:** the latest tag and `main`. Blood itself is pre-alpha (`0.0.x`), so fixes are not
carried back to older versions.

**Not a vulnerability here,** since the README describes it:

- Logins and traffic that can be read on the way: there is no TLS.
- One client using all of `max_clients` or `connects`, or guessing logins: there is no limit per client.
- What your own `Dial` and `Resolve` allow and how long they take, and what a proxy further up does with
  a target.

A way to reach the host's DNS from inside the package is a vulnerability, and so is anything a client or
a proxy can send that stops the program.
