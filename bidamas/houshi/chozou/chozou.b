@moduledoc """
chozou (貯蔵, storage) — what a service keeps and reads back.

Three levels: `chozou/teeburu` reads and writes a service's rows in Postgres,
`chozou/kiibariu` caches in Valkey and Redis, and `chozou/sutoriimu` carries
NATS JetStream streams and the outbox. A fourth, `chozou/aite`, starts the
real Postgres, Valkey and NATS peers their integration tests run against. The
root defines nothing; a `use("chozou")` brings all four.

    houshi::chozou::sutoriimu::api("s", "INFO") #=> "$JS.API.STREAM.INFO.s"
"""

test "the root reaches each of its levels by the path below it"
  assert houshi::chozou::teeburu::quoted("t") == "\"t\""
  assert houshi::chozou::kiibariu::versioned_key("o", "h", :order, 1) ==
    "o:vh:order:1"
  assert houshi::chozou::sutoriimu::api("s", "INFO") == "$JS.API.STREAM.INFO.s"
end
