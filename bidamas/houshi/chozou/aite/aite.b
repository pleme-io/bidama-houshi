@moduledoc """
aite (相手) — the real peers chozou's levels are tested against: a
valkey-server, a JetStream nats-server and a PostgreSQL, each started on a
free loopback port in a directory of its own and stopped when its test ends,
so no test sees another's data. A peer that is not on PATH raises :peer; it is
never a skip.

    free_port > 0 #=> true
"""

use("kyohi", [:raised])
use("moji", [:trim])
use("retsu", [:size])
use("shisutemu", [:run_capture])
use("tesuto", %i[around fresh_dir])

@doc """
free_port: a loopback port nothing listens on: the one the system gave a
listener that is now closed.

    free_port > 0 #=> true
"""
def free_port()
  l = tcp_listen("127.0.0.1:0")
  p = tcp_port(l)
  tcp_close(l)
  p
end

@doc """
on_path: the absolute path of the executable `name` on PATH. A name PATH does
not hold raises :peer naming it, so a missing peer is a red test.

    raised(() -> on_path("no-such-peer-here")) #=> :peer
"""
def on_path(name)
  hits = filter(
    (p) -> path_exists(p),
    map((d) -> path_join(d, name), split(getenv("PATH", ""), ":"))
  )
  if hits == []
    raise(:peer, "#{name} is not on PATH")
  else
    hits[0]
  end
end

@doc """
listening: waits until something accepts on the loopback `port`, for at most
`left_ms`, then raises :peer naming the port.

    raised(() -> listening(free_port, 0)) #=> :peer
"""
def listening(port, left_ms)
  if integer?(tcp_connect_ms("127.0.0.1", port, 200))
    port
  elsif left_ms <= 0
    raise(:peer, "nothing listened on #{to_s(port)}")
  else
    sleep_ms(20)
    listening(port, left_ms - 20)
  end
end

@doc """
started: runs `argv` to its end, and raises :peer with the reason when it did
not exit 0.

    raised(() -> started(["no-such-peer-here"])) #=> :peer
"""
def started(argv)
  r = run_capture(argv)
  if not r[:ok]
    raise(:peer, r[:why])
  end
  r
end

@doc """
stop: ends a peer: its stop command when it has one, else a signal to the pid
it recorded.

    stop({pid: "/no/such/pid"}) #=> nil
"""
def stop(peer)
  if peer[:stop] != nil
    run_capture(peer[:stop])
  elsif path_exists(peer[:pid])
    run_capture(["kill", trim(read_file(peer[:pid]))])
  end
  nil
end

@doc """
ready: the peer once its port accepts; a peer that never listens is stopped
before the reason is raised again, so a failed start leaves no process behind.
"""
def ready(peer)
  listening(peer[:port], 15000)
  peer
rescue e
  stop(peer)
  raise(e)
end

@doc """
daemon: starts `cmd args` detached through daemonize, its pid in the peer's
directory, and answers the peer {port:, dir:, pid:} once its port accepts.
"""
def daemon(dir, port, cmd, args)
  pid = path_join(dir, "pid")
  started(
    append(
      [
        on_path("daemonize"),
        "-p",
        pid,
        "-o",
        path_join(dir, "out"),
        "-e",
        path_join(dir, "err"),
        "-c",
        dir,
        on_path(cmd)
      ],
      args
    )
  )
  ready({port:, dir:, pid:})
end

@doc """
with_peer: runs `body` on the peer `start` answers and stops the peer however
the body ends.

    with_peer(() -> {pid: "/no/such/pid"}, (p) -> p[:pid]) #=> "/no/such/pid"
"""
def with_peer(start, body)
  around(start, stop, body)
end

@doc """
valkey: a valkey-server on a free port, saving nothing, with `password`
required when it is not nil.
"""
def valkey(password)
  port = free_port
  dir = fresh_dir("valkey")
  auth = if password.nil?
    []
  else
    ["--requirepass", password]
  end
  daemon(
    dir,
    port,
    "valkey-server",
    append(
      [
        "--port",
        to_s(port),
        "--bind",
        "127.0.0.1",
        "--save",
        "",
        "--appendonly",
        "no",
        "--dir",
        dir
      ],
      auth
    )
  )
end

@doc """
nats: a nats-server with JetStream on a free port, its store in the peer's
directory.
"""
def nats()
  port = free_port
  dir = fresh_dir("nats")
  conf = path_join(dir, "nats.conf")
  write_file(
    conf,
    unlines(
      [
        "host: 127.0.0.1",
        "port: #{to_s(port)}",
        "jetstream { store_dir: \"#{path_join(dir, "js")}\" }"
      ]
    )
  )
  daemon(dir, port, "nats-server", ["-c", conf])
end

@doc """
postgres: a PostgreSQL cluster made by initdb for the role blue with trust
auth, started by pg_ctl on a free port, its socket in the peer's directory.
"""
def postgres()
  port = free_port
  dir = fresh_dir("pg")
  data = path_join(dir, "data")
  started([on_path("initdb"), "-D", data, "-U", "blue", "--auth=trust"])
  ctl = on_path("pg_ctl")
  started(
    [
      ctl,
      "-D",
      data,
      "-o",
      "-p #{to_s(port)} -k #{dir} -c listen_addresses=127.0.0.1",
      "-w",
      "start",
      "-l",
      path_join(dir, "log")
    ]
  )
  {port:, dir:, stop: [ctl, "-D", data, "-m", "immediate", "stop"]}
end

@doc """
pg_url: the url of the postgres database on a postgres peer.

    pg_url({port: 5433}) #=> "postgres://blue@127.0.0.1:5433/postgres"
"""
def pg_url(p)
  "postgres://blue@127.0.0.1:#{to_s(p[:port])}/postgres"
end

@doc """
loopback: the connection settings of a peer on loopback, with TLS off.

    loopback({port: 6380}) #=> {host: "127.0.0.1", port: 6380, tls: false}
"""
def loopback(p)
  {host: "127.0.0.1", port: p[:port], tls: false}
end

@doc """
jetstream_url: the url of a nats peer.

    jetstream_url({port: 4223}) #=> "nats://127.0.0.1:4223"
"""
def jetstream_url(n)
  "nats://127.0.0.1:#{to_s(n[:port])}"
end

test "a missing peer, a failed start and a silent port each raise :peer by name"
  assert raised(() -> on_path("no-such-peer-here")) == :peer
  assert raised(() -> started(["no-such-peer-here"])) == :peer
  assert raised(() -> listening(free_port, 0)) == :peer
end

test "each peer accepts on its port while its test runs", {
  kind: :integration,
  allow: %i[clock environment filesystem network process]
}
  ports = map(
    fn(start)
      p = with_peer(
        start,
        fn(peer)
          assert listening(peer[:port], 0) == peer[:port]
          peer[:port]
        end
      )
      p
    end,
    [() -> valkey(nil), () -> nats, () -> postgres]
  )
  assert size(ports) == 3
end
