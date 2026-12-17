//// Structured types for `silico/system`.
////
//// Composes `silico/cpu/types`, `silico/gpu/types`, and `silico/npu/types`
//// using Gleam's built-in `Result(a, Nil)` for optional fields.

import silico/cpu/types as cpu_types
import silico/gpu/types as gpu_types
import silico/npu/types as npu_types

pub type ProbeMethod {
  Auto
  Nif
  PureErlang
  Beam
}

pub type ProbeError {
  NifNotLoaded(String)
  UnsupportedOs(String)
  InvalidMethod(String)
  ProbeFailed(String)
}

pub type NifStatus {
  NifStatus(cpu: Bool, gpu: Bool, npu: Bool)
}

pub type CapabilityValue {
  CapString(String)
  CapInt(Int)
  CapFloat(Float)
  CapBool(Bool)
  CapStringList(List(String))
  CapIntList(List(Int))
}

pub type Probe {
  Probe(complete: Bool, warnings: List(String))
}

pub type Host {
  Host(
    os: String,
    arch: String,
    endian: cpu_types.Endian,
    ptr_bits: Int,
    brand: Result(String, Nil),
    vendor: Result(String, Nil),
    libc_abi: Result(String, Nil),
    kernel_release: Result(String, Nil),
  )
}

pub type System {
  System(
    vsn: Int,
    probe: Probe,
    host: Host,
    cpu: cpu_types.Topology,
    gpu: Result(gpu_types.Snapshot, Nil),
    npu: Result(npu_types.Snapshot, Nil),
  )
}
