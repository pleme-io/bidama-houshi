use("hadome", %i[failures measurement parse receipt_kinds receipt_refusal])
use("kyohi", [:why])
use("moji", %i[after_first before_first lines])
use("retsu", %i[first flat_map])
use("tesuto", [:level])

def entries()
  [
    level(
      "*",
      :enforce,
      "a definition is reached by a test beside it; recorded debt may shrink, never grow"
    )
  ]
end

@doc """
ledger: The recorded debt's file, `gen/test-beside.baseline` beside this program. The repository owns it: hadome rows (`untested: <package> <n>`, `unbranched: <package> <n>`) and a `# receipt:` line for each rise. repo-forge renders this program and never writes the ledger.
"""
def ledger()
  path_join(path_dirname(here), "test-beside.baseline")
end

def here()
  raise(:here, "")
rescue :here as e
  before_first(first(e.trace), ":")
end

def recorded()
  read_file(ledger)
end

@doc """
policy: The policy `checks.test-beside` judges houshi by (the Bluefile's `coverage("gen/test-beside.b")`), which `blue run gen/test-beside.b -- policy` prints: every level at enforce, no waiver, and the debt the ledger records, which may shrink and never grow.

    policy[:recorded] == recorded #=> true
"""
def policy()
  {entries:, recorded:}
end

@doc """
receipts: The `# receipt:` lines of a ledger's text.

    receipts(unlines(["# receipt: correctness: x", "untested: p 1"])) #=> ["# receipt: correctness: x"]
"""
def receipts(text)
  filter((l) -> starts_with?(l, "# receipt: "), lines(text))
end

@doc """
risen: The rows of `now` that are new or larger than in `base`, each a hadome refusal naming the row.

    risen("untested: p 2", "untested: p 1") #=> []
    length(risen("untested: p 1", "untested: p 2")) #=> 1
    length(risen("", "unbranched: p 1")) #=> 1
"""
def risen(base, now)
  rows = parse(base)
  ahead = parse(now)
  flat_map(
    %w[untested unbranched],
    fn(k)
      failures(
        rows,
        k,
        map(
          (r) -> measurement(r[:key], r[:size]),
          filter((r) -> r[:kind] == k, ahead)
        )
      )
    end
  )
end

@doc """
ratchet_of: Why the ledger `now` may not follow `base`, or nil when it may: a row may shrink or hold; a new or larger row needs a new `# receipt: <kind>: <why>` line with a kind of hadome's receipt_kinds.

    ratchet_of("untested: p 2", "untested: p 1") #=> nil
    ratchet_of("untested: p 1", "untested: p 2") != nil #=> true
    ratchet_of("untested: p 1", unlines(["# receipt: capability: the parser", "untested: p 2"])) #=> nil
    ratchet_of("untested: p 1", unlines(["# receipt: later", "untested: p 2"])) != nil #=> true
"""
def ratchet_of(base, now)
  rises = risen(base, now)
  fresh = filter((r) -> not member?(r, receipts(base)), receipts(now))
  bad = filter(
    (r) -> r != nil,
    map((r) -> receipt_refusal(after_first(r, "# receipt: ")), fresh)
  )
  if rises == []
    nil
  elsif fresh == []
    "#{join(map(why, rises), "; ")}: a new or larger row needs a new `# receipt: <kind>: <why>` line, kind one of #{join(receipt_kinds, ", ")}"
  elsif bad != []
    join(map(why, bad), "; ")
  end
end

@doc """
ledger_at: The ledger's text at the commit `rev`, "" when that commit holds none. A `rev` this checkout cannot resolve raises, so a shallow clone is never read as an empty ledger.
"""
def ledger_at(rev)
  if exec_capture(
      "git",
      "rev-parse",
      "--verify",
      "--quiet",
      "#{rev}^{commit}"
    ).status != 0
    raise(:ratchet, "#{rev} is no commit in this checkout; fetch it first")
  end
  at = "#{rev}:gen/test-beside.baseline"
  if exec_capture("git", "cat-file", "-e", at).status == 0
    exec_capture("git", "show", at).stdout
  else
    ""
  end
end

def main()
  if argv == ["policy"]
    write_stdout(json_stringify(policy))
  elsif length(argv) == 2 and first(argv) == "ratchet"
    why = ratchet_of(ledger_at(argv[1]), recorded)
    if why != nil
      raise(:ratchet, why)
    end
    write_stdout(
      unlines(["test-beside: the ledger holds or shrinks against #{argv[1]}"])
    )
  else
    raise(:usage, "blue run gen/test-beside.b -- policy | ratchet REV")
  end
end
