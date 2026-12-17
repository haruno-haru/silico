//// Unified read-only CPU, GPU, and NPU hardware topology and capabilities
//// introspection for Gleam on the BEAM.
////
//// Composes `silico/cpu`, `silico/gpu`, and `silico/npu` into a single
//// `System` snapshot while preserving each subsystem's native types.

import silico/cpu
import silico/cpu/types as cpu_types
import silico/gpu
import silico/gpu/types as gpu_types
import silico/npu
import silico/npu/types as npu_types
import silico/types.{
  type CapabilityValue, type NifStatus, type ProbeError, type ProbeMethod,
  type System, Auto, Beam, Host, InvalidMethod, Nif, NifNotLoaded, Probe,
  ProbeFailed, PureErlang, System, UnsupportedOs,
}

/// Returns per-subsystem NIF load status (`cpu`, `gpu`, `npu`).
@external(erlang, "silico_gleam_ffi", "nif_status")
pub fn nif_status() -> NifStatus

/// Probes CPU, GPU, and NPU subsystems using `Auto`.
pub fn probe() -> Result(System, ProbeError) {
  probe_with(Auto)
}

/// Probes CPU, GPU, and NPU subsystems using an explicit method (`Auto`, `Nif`,
/// `PureErlang`, or `Beam`).
pub fn probe_with(method: ProbeMethod) -> Result(System, ProbeError) {
  do_probe(method, False)
}

/// Forces a fresh CPU topology refresh alongside live GPU and NPU probes.
pub fn refresh(method: ProbeMethod) -> Result(System, ProbeError) {
  do_probe(method, True)
}

/// Returns the disjoint merged capability vector across CPU, GPU, and NPU using `Auto`.
pub fn capabilities() -> Result(List(#(String, CapabilityValue)), ProbeError) {
  capabilities_with(Auto)
}

/// Returns the disjoint merged capability vector using an explicit method.
@external(erlang, "silico_gleam_ffi", "capabilities")
pub fn capabilities_with(
  method: ProbeMethod,
) -> Result(List(#(String, CapabilityValue)), ProbeError)

/// Formats CPU, GPU, and NPU hardware summaries as a multi-section string using `Auto`.
pub fn format_system() -> Result(String, ProbeError) {
  format_system_with(Auto)
}

/// Formats CPU, GPU, and NPU hardware summaries using an explicit method.
@external(erlang, "silico_gleam_ffi", "format_system")
pub fn format_system_with(method: ProbeMethod) -> Result(String, ProbeError)

fn do_probe(method: ProbeMethod, force_refresh: Bool) -> Result(System, ProbeError) {
  let cpu_method = to_cpu_method(method)
  let cpu_res = case force_refresh {
    True -> cpu.refresh_topology(cpu_method)
    False -> cpu.topology_with(cpu_method)
  }
  case cpu_res {
    Error(err) -> Error(map_cpu_error(err))
    Ok(cpu_topo) ->
      case method {
        Beam ->
          Ok(build_system(
            cpu_topo,
            Error(Nil),
            Error(Nil),
            False,
            ["gpu_probe_skipped:beam_method", "npu_probe_skipped:beam_method"],
          ))
        Auto -> {
          let #(gpu_opt, gpu_ok, gpu_warns) = case gpu.probe_with(gpu_types.Auto) {
            Ok(snap) -> #(Ok(snap), snap.probe.complete, [])
            Error(err) -> #(Error(Nil), False, ["gpu_probe_unavailable:" <> gpu_err_tag(err)])
          }
          let #(npu_opt, npu_ok, npu_warns) = case npu.probe_with(npu_types.Auto) {
            Ok(snap) -> #(Ok(snap), snap.probe.complete, [])
            Error(err) -> #(Error(Nil), False, ["npu_probe_unavailable:" <> npu_err_tag(err)])
          }
          Ok(build_system(
            cpu_topo,
            gpu_opt,
            npu_opt,
            gpu_ok && npu_ok,
            append_list(gpu_warns, npu_warns),
          ))
        }
        Nif -> probe_strict(cpu_topo, gpu_types.Nif, npu_types.Nif)
        PureErlang -> probe_strict(cpu_topo, gpu_types.PureErlang, npu_types.PureErlang)
      }
  }
}

fn probe_strict(
  cpu_topo: cpu_types.Topology,
  gpu_method: gpu_types.ProbeMethod,
  npu_method: npu_types.ProbeMethod,
) -> Result(System, ProbeError) {
  case gpu.probe_with(gpu_method) {
    Error(err) -> Error(map_gpu_error(err))
    Ok(gpu_snap) ->
      case npu.probe_with(npu_method) {
        Error(err) -> Error(map_npu_error(err))
        Ok(npu_snap) ->
          Ok(build_system(
            cpu_topo,
            Ok(gpu_snap),
            Ok(npu_snap),
            gpu_snap.probe.complete && npu_snap.probe.complete,
            [],
          ))
      }
  }
}

fn build_system(
  cpu_topo: cpu_types.Topology,
  gpu_opt: Result(gpu_types.Snapshot, Nil),
  npu_opt: Result(npu_types.Snapshot, Nil),
  complete: Bool,
  warnings: List(String),
) -> System {
  let kernel_release = case gpu_opt {
    Ok(g) ->
      case g.host.kernel_release {
        Ok(kr) -> Ok(kr)
        Error(Nil) -> npu_kernel_release(npu_opt)
      }
    Error(Nil) -> npu_kernel_release(npu_opt)
  }
  let host =
    Host(
      os: cpu_topo.host.os,
      arch: cpu_topo.host.arch,
      endian: cpu_topo.host.endian,
      ptr_bits: cpu_topo.host.ptr_bits,
      brand: cpu_topo.host.brand,
      vendor: cpu_topo.host.vendor,
      libc_abi: cpu_topo.host.libc_abi,
      kernel_release: kernel_release,
    )
  System(
    vsn: 1,
    probe: Probe(complete: complete, warnings: warnings),
    host: host,
    cpu: cpu_topo,
    gpu: gpu_opt,
    npu: npu_opt,
  )
}

fn npu_kernel_release(npu_opt: Result(npu_types.Snapshot, Nil)) -> Result(String, Nil) {
  case npu_opt {
    Ok(n) -> n.host.kernel_release
    Error(Nil) -> Error(Nil)
  }
}

fn to_cpu_method(method: ProbeMethod) -> cpu_types.ProbeMethod {
  case method {
    Auto -> cpu_types.Auto
    Nif -> cpu_types.Nif
    PureErlang -> cpu_types.PureErlang
    Beam -> cpu_types.Beam
  }
}

fn map_cpu_error(err: cpu_types.ProbeError) -> ProbeError {
  case err {
    cpu_types.NifNotLoaded -> NifNotLoaded("cpu")
    cpu_types.UnsupportedOs -> UnsupportedOs("cpu")
    cpu_types.InvalidMethod(s) -> InvalidMethod(s)
    cpu_types.ProbeFailed(s) -> ProbeFailed("cpu: " <> s)
  }
}

fn map_gpu_error(err: gpu_types.ProbeError) -> ProbeError {
  case err {
    gpu_types.NifNotLoaded -> NifNotLoaded("gpu")
    gpu_types.UnsupportedOs -> UnsupportedOs("gpu")
    gpu_types.InvalidMethod(s) -> InvalidMethod(s)
    gpu_types.ProbeFailed(s) -> ProbeFailed("gpu: " <> s)
  }
}

fn map_npu_error(err: npu_types.ProbeError) -> ProbeError {
  case err {
    npu_types.NifNotLoaded -> NifNotLoaded("npu")
    npu_types.UnsupportedOs -> UnsupportedOs("npu")
    npu_types.InvalidMethod(s) -> InvalidMethod(s)
    npu_types.ProbeFailed(s) -> ProbeFailed("npu: " <> s)
  }
}

fn gpu_err_tag(err: gpu_types.ProbeError) -> String {
  case err {
    gpu_types.NifNotLoaded -> "nif_not_loaded"
    gpu_types.UnsupportedOs -> "unsupported_os"
    gpu_types.InvalidMethod(s) -> s
    gpu_types.ProbeFailed(s) -> s
  }
}

fn npu_err_tag(err: npu_types.ProbeError) -> String {
  case err {
    npu_types.NifNotLoaded -> "nif_not_loaded"
    npu_types.UnsupportedOs -> "unsupported_os"
    npu_types.InvalidMethod(s) -> s
    npu_types.ProbeFailed(s) -> s
  }
}

fn append_list(a: List(a), b: List(a)) -> List(a) {
  case a {
    [] -> b
    [head, ..tail] -> [head, ..append_list(tail, b)]
  }
}
