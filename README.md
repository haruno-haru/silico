# silico

Unified read-only CPU, GPU, and NPU hardware topology and capabilities
introspection for Erlang, Elixir, and Gleam.

`silico` is a thin, zero-NIF umbrella package that composes
[`silico_cpu`](https://hex.pm/packages/silico_cpu),
[`silico_gpu`](https://hex.pm/packages/silico_gpu), and
[`silico_npu`](https://hex.pm/packages/silico_npu) into a single Hex package
(`mix`, `rebar3`, `gleam`).

```elixir
iex> {:ok, summary} = Silico.format_system(); IO.puts(summary)
Silico.CPU (macos/aarch64, method=nif)
  Brand:    Apple A18 Pro
  Memory:   page=16384 B, cache_line=128 B, model=weak
  ISA:      profile=armv9.2-a, features=[aes,bf16,bti,crc32,dit,dotprod,fcma,fhm,flagm,flagm2,fp16,frintts,i8mm,jscvt,lse,lse2,neon,paca,pmull,rcpc,rcpc2,sb,sha1,sha2,sha3,sha512,sme,sme2,sme_f64f64,sme_i16i64] vlen=128b sme_svl=512b
  CPUs:     logical=6, physical=6, hybrid=true
  Affinity: cpus=[0-5], model=qos_tiers
  Perf Levels (fastest-first):
    [0] Performance (performance) cpus=[4-5] phys=2 max=4.04GHz L2=16MiB
    [1] Efficiency (efficiency) cpus=[0-3] phys=4 max=2.42GHz L2=4MiB
  Clusters:
    cluster 0 (tier=0 die=0 type=P src=iokit): cpus=[4-5]
    cluster 1 (tier=1 die=0 type=E src=iokit): cpus=[0-3]

Silico.GPU (macos/aarch64, method=nif, devices=1)
  [0] sgx  Apple / agx (Apple A18 Pro)  kind=integrated  bus=soc  roles=compute,graphics  mem=unified  cu=5  freq=338-1470MHz  state=ready  driver=com.apple.AGXG17P 353.16

Silico.NPU (macos/aarch64, method=nif, devices=1)
  [0] ane  Apple / ane (arch=h17)  bus=soc  state=ready  cores=16  freq=396-2172MHz  driver=com.apple.driver.AppleH16ANEInterface
:ok
```

## Quick Start

### Elixir (`mix`)

```elixir
# mix.exs
def deps do
  [{:silico, "~> 0.1.1"}]
end
```

```elixir
{:ok, summary} = Silico.format_system()
IO.puts(summary)

{:ok, sys} = Silico.system()
{:ok, caps} = Silico.capabilities(sys)       # disjoint union of cpu/topology/mem/abi/gpu/npu keys
Silico.CPU.has_feature?(sys.cpu, :bf16)      # native sub-snapshots work directly with sub-packages
Silico.GPU.devices(sys.gpu)
Silico.NPU.devices(sys.npu)
json = Jason.encode!(sys)                    # also supports Elixir 1.18+ JSON.encode!/1
```

### Erlang (`rebar3`)

```erlang
%% rebar.config
{deps, [{silico, "0.1.1"}]}.
```

```erlang
{ok, Summary} = silico:format_system(),
io:format("~ts~n", [Summary]),

{ok, Sys}  = silico:system(),
{ok, Caps} = silico:capabilities(Sys),
Json       = iolist_to_binary(json:encode(Sys)).   %% OTP 27+ stdlib json
```

### Gleam (`gleam`)

```toml
# gleam.toml
[dependencies]
silico = ">= 0.1.0 and < 1.0.0"
```

```gleam
import silico/system
import silico/types.{PureErlang}

pub fn inspect() {
  let assert Ok(summary) = system.format_system()
  let assert Ok(sys) = system.probe()
  let assert Ok(caps) = system.capabilities()
  let assert Ok(pure) = system.probe_with(PureErlang)
  #(summary, sys, caps, pure)
}
```

## Design and Semantics

- **Zero native code of its own**: `silico` delegates all hardware probing to `silico_cpu`, `silico_gpu`, and `silico_npu` (each ships SHA-256 verified prebuilt NIFs plus pure-Erlang fallbacks).
- **Native sub-snapshots preserved untouched**: `sys.cpu`, `sys.gpu`, and `sys.npu` are the exact structs/maps returned by the individual packages, while `sys.host` merges `kernel_release` into CPU host metadata.
- **Caching vs. live probing**: `system/0,1` reuses `silico_cpu`'s `persistent_term` cache unless `force_refresh: true` is passed, and always probes `silico_gpu` and `silico_npu` live.
- **Graceful partial-platform degradation**:
  - Under `:auto` (default), if GPU or NPU probing is unsupported on the host OS (e.g. Wasm, Windows, or FreeBSD), `gpu` / `npu` degrade to `nil` (omitted in Erlang, `Error(Nil)` in Gleam) with top-level warnings and `probe.complete == false`, while CPU topology still succeeds.
  - Under `:beam`, GPU and NPU probes are skipped cleanly and CPU uses the sandbox-safe BEAM fallback.
  - Under explicit `:nif` or `:pure_erlang`, any subsystem error is returned immediately as `{:error, {subsystem, reason}}`.
- **Single-subsystem installs**: if your project only needs one domain, depend directly on `silico_cpu`, `silico_gpu`, or `silico_npu` instead of `silico`.

## License

Apache License 2.0 -- see [LICENSE](LICENSE).
