# Changelog

All notable changes to this project will be documented in this file.

## [0.1.0] - 2026-12-17

### Added
- Unified zero-NIF Hex package (`silico`) composing `silico_cpu`, `silico_gpu`, and `silico_npu` for Erlang (`silico`), Elixir (`Silico`), and Gleam (`silico/system`).
- Single-call system hardware introspection (`system/0,1` / `Silico.system/0,1` / `silico/system.probe/0`) returning a unified `System` snapshot with merged `host` metadata (`os`, `arch`, `endian`, `ptr_bits`, `brand`, `vendor`, `libc_abi`, `kernel_release`) and untouched per-subsystem snapshots (`cpu`, `gpu`, `npu`).
- Graceful partial-platform degradation under `:auto` and `:beam` methods (keeping CPU topology working on Wasm/unsupported OS targets while recording top-level warnings and setting `probe.complete` to `false`) with strict error propagation for explicit `:nif` and `:pure_erlang` methods.
- Disjoint merged capability projection (`capabilities/0,1`) combining `"cpu.*"`, `"topology.*"`, `"mem.*"`, `"abi.*"`, `"gpu.*"`, and `"npu.*"` keys, unified multi-section `format_system/0,1`, per-subsystem `nif_status/0`, and JSON encoding (`Jason.Encoder`, Elixir 1.18+ `JSON.Encoder`, OTP 27+ `json:encode/1`).
