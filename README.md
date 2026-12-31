# blood_socks

SOCKS5 and HTTP CONNECT proxies, client and server, for [Blood](https://github.com/anomalyco/blood).

- SOCKS5: `CONNECT` to IPv4, IPv6 and names, with or without a user name and password
- HTTP: `CONNECT` with or without a `Basic` login
- One server port speaks both

The package opens no socket and looks up no name. You supply both, and the compiler holds it to that.

## Install

```sh
blood pkg add github:sting8k/blood-netip@v0.2.0 --name blood_netip
blood pkg add github:sting8k/blood-socks@v0.2.0 --name blood_socks --caps Scheduler
```

Your code names proxy addresses with `blood_netip`, so it needs both.

## Client

```blood
namespace demo

/// Connects to `to` through the SOCKS5 proxy at `proxy`, within ten seconds once connected to it.
pub fn dial_through(proxy: blood_netip.AddrPort, to: blood_socks.Target) -> std.os.Fd needs { blood_socks.Dial, blood_socks.Stream, blood_socks.Wait } fails { blood_socks.Error } {
    provide { blood_socks.Connect.Socks5(proxy, .None, 10_000) } { blood_socks.Connect.connect(to)? }
}
```

`Connect.Http` takes the same arguments. `Target.parse("example.com:443")` makes a target; a name
goes to the proxy as it is and is looked up there. The connection you get back is non-blocking.

## Server

`serve(listener, config)` runs until the listener is gone or its task is cancelled, and then closes
every connection it holds. `Config.access` has no default, so an open proxy has to be asked for.

`example/` is a whole program, a server and a client. Copy its `net.blood`: it holds the layers
over `std.sys` that a program needs.

| Service | What you supply |
|---|---|
| `Dial` | connects to an address, and decides which are allowed |
| `Resolve` | looks up a name; only `Connect.Direct` needs it |
| `Stream` | reads and writes a connection, where TLS could go |
| `Wait`, `Listener` | poll and accept |
| `Connect` | how the server reaches a target: `Connect.Direct`, or another proxy |

One task holds every client and tunnel, so a silent one costs file descriptors and no thread. Only
`Connect` calls take a thread, at most `Config.connects` at once.
All tunnels therefore share one CPU core, which limits what several busy ones move together.

## No DNS behind your back

The package's `caps` leave out `.Net`, so where it is fetched the compiler refuses any use of
`std.sys.Dns` or `std.sys.Net` in it; `tools/check_no_host_dns.sh` shows that. A program that uses
`Connect.Direct` without a `Resolve` is refused too.

You can still undo this yourself: by granting `.Net` to the package in your `deps`, or with a
`Resolve` that asks the host's DNS, as the example's `HostResolve` does on purpose.

## Before you expose a server

- **`Dial` is the guard, with `Connect.Direct`.** It sees every address, also the ones a name led
  to, with IPv4-mapped ones already as IPv4. Without a rule there, clients reach your own machine
  and network. The example's `is_public` is such a rule.
- **Behind another proxy it guards nothing.** With `Connect.Socks5` or `Connect.Http` in the server,
  `Dial` sees only that proxy's address, never the client's target. Put the rule in that proxy, or
  in a `Connect` of your own.
- **Logins are not encrypted** by either protocol. Wrong ones are not counted or slowed down.
- **There is no limit per client.** One client can use all of `max_clients`, or all of `connects`
  with targets that do not answer. Others then wait until `Dial` gives up, ten seconds in the
  example, and eight times that for a name with eight such addresses: `Connect.Direct` tries no
  more than eight. Tunnels already open go on.
- **`Dial` and `Resolve` must limit their own time.** The package cannot interrupt them. The
  example's `HostResolve` has no limit of its own; it takes as long as the host's DNS does.
- **File descriptors:** a tunnel takes two. When the process runs out, new clients are turned away
  or wait, and open tunnels go on. Keep `max_clients` below half your limit (`ulimit -n`).

## Performance

Medians over loopback on arm64: the server in `example/`, built with `blood` 0.0.26 `--release`,
against Go 1.27.5 with `go-socks5` for SOCKS5 and `net/http` for `CONNECT`.

| SOCKS5 / `CONNECT` | blood_socks | Go |
|---|---|---|
| Relay, 1 tunnel | 6.4 / 5.6 GB/s | 4.9 / 4.9 GB/s |
| Relay, 8 tunnels | 4.0 / 4.2 GB/s | 4.1 / 4.2 GB/s |
| New connection | 135 / 114 µs | 136 / 119 µs |
| Peak memory, 1 tunnel | 3.9 / 3.8 MB | 8.0 / 8.2 MB |
| Binary with both | 0.65 MB | 5.56 MB |

- With one tunnel the runs varied enough to overlap. Much of that lead is probably the buffer: 64 KB
  here, 32 KB in Go's `io.Copy`.
- With several tunnels Go uses several cores, and this server one.
- Go's binary includes TLS and HTTP/2 from `net/http`; with SOCKS5 alone it is about 2.3 MB.

## Not included

SOCKS4, `BIND` and `UDP ASSOCIATE` (refused with code 7), GSSAPI logins, TLS, and plain HTTP
requests through the proxy (`GET http://...`, refused with 405).
