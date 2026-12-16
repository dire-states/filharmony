# filharmony

> **Experimental.** Built for a private test network. Not audited. It can lose funds and sectors, and nothing about its interfaces is stable. Do not use it on mainnet.

A standalone Filecoin storage miner made of independent daemons, written against a private test network (`dragonfly`: Lotus 1.39.1, network version 29, 512 MiB sectors). It also works on calibnet: it has sealed 32 GiB sectors there and proves them with Window PoSt (block production is not yet tested there). It talks to a Lotus full node over JSON-RPC and does everything else itself: sealing, Window PoSt, block production. Each daemon lives in its own repo; this repo only ties them together.

```
wdpost (Window PoSt) ─┐
winpost (blocks) ─────┼── control protocol v1 ──  mcp · web · fhctl
sealer(s) ────────────┘
          └── Lotus node ── fm-* proving binaries (filosophy)
```

| Repo | Binary | Listens (default) | Does |
|---|---|---|---|
| `filharmony-common` | `fhctl` (CLI) | — | Shared Go packages, the control protocol, the CLI |
| `filharmony-wdpost` | `filharmony-wdpost` | 127.0.0.1:8701 | Window PoSt for every deadline, fault recovery |
| `filharmony-winpost` | `filharmony-winpost` | 127.0.0.1:8702 | Elections and block production |
| `filharmony-sealer` | `filharmony-sealer` | 127.0.0.1:8711 | Sector state machine, sealing jobs, Snap Deals; the admin sealer creates the miner |
| `filharmony-nisealer` | `filharmony-nisealer`, `filharmony-nicommit` | 127.0.0.1:8712 | Seals NI-PoRep sectors offline; `nicommit` commits them |
| `filharmony-mcp` | `filharmony-mcp` | 127.0.0.1:8720 or stdio | MCP server over all daemons |
| `filharmony-web` | `filharmony-web` | 127.0.0.1:8642 | Web UI over all daemons |
| `filosophy` | `fm-*` | — | The proving task binaries (Rust) the daemons run |

## Layout

The repos must sit next to each other under these names; the Go repos import `common` through a `replace … => ../common` directive, and the example configs and tests find `filosophy` and the shared `run/` by relative path.

```
<root>/
  filharmony/            this repo
    common/ wdpost/ winpost/ sealer/ nisealer/ mcp/ web/
    run/                 shared runtime data, git-ignored
      params/            proof parameters (link filosophy/run/params here before `make params`)
      parents/           parent cache
      tokens/            node and control tokens, mode 0600
  filosophy/
```

`./clone-all.sh` clones the other repos (`github.com/dire-states/filharmony-<name>` and `github.com/dire-states/filosophy`) into that layout.

## Requirements

- Linux (process groups, `/proc`, `flock`), Go 1.27.3 or later, and for filosophy the Rust toolchain it pins plus hwloc.
- A Lotus full node on the network you configure, and API tokens for it: one with `sign` rights for the daemons that send messages or sign blocks, a read-only one for the front ends.
- The proof parameters for your sector size (`make params` in filosophy).

## Build and test

```sh
make -C ../filosophy          # the fm-* binaries, into filosophy/bin
make -C ../filosophy params   # proof params, into filosophy/run/params
make                          # every daemon, into <repo>/bin
make test                     # go vet and go test -race in every repo
```

`make test` builds nothing into `bin/`, so it is safe next to a running miner. The sealer and nisealer tests seal real 2 KiB sectors and take a few minutes.

## Running

Each repo's README has its config (copy `conf/*.example.toml` to `run/`, which is git-ignored), its systemd user unit in `deploy/`, and its restart rule:

| Daemon | Restart |
|---|---|
| `wdpost` | only when none of the miner's deadlines is open |
| `winpost`, `mcp`, `web` | any time |
| `sealer`, `nisealer` | only when no job runs |

A control token is any long random string in a file only you can read:

```sh
mkdir -p run/tokens && chmod 700 run/tokens
openssl rand -hex 32 > run/tokens/wdpost && chmod 600 run/tokens/wdpost
```

Start with `common/README.md` for the architecture and the control protocol, then `sealer/README.md` for the life of a sector. `KNOWN-ISSUES.md` lists what is known to be missing or rough.

`CALIBNET.md` is a step-by-step runbook for a fresh machine: GPU build, a 32 GiB sector sealed and proven on the calibration network. It has been followed end to end (December 2026).

## License

Dual-licensed under MIT or Apache-2.0, at your option.
