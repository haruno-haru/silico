import silico/system
import silico/types.{Beam, PureErlang}

pub fn main() {
  test_live_system()
  test_pure_erlang_and_beam()
  Nil
}

fn test_live_system() {
  let _status = system.nif_status()
  let assert Ok(sys) = system.probe()
  let assert True = sys.vsn == 1
  let assert True = sys.cpu.logical_cpus >= 1

  let assert Ok(caps) = system.capabilities()
  let assert True = has_cap(caps, "cpu.arch")
  let assert True = has_cap(caps, "gpu.count")
  let assert True = has_cap(caps, "npu.count")

  let assert Ok(summary) = system.format_system()
  let assert True = summary != ""
  Nil
}

fn test_pure_erlang_and_beam() {
  let assert Ok(pure_sys) = system.probe_with(PureErlang)
  let assert True = pure_sys.vsn == 1

  let assert Ok(beam_sys) = system.probe_with(Beam)
  let assert False = beam_sys.probe.complete
  let assert Error(Nil) = beam_sys.gpu
  let assert Error(Nil) = beam_sys.npu
  Nil
}

fn has_cap(caps: List(#(String, a)), target: String) -> Bool {
  case caps {
    [] -> False
    [#(k, _), ..rest] ->
      case k == target {
        True -> True
        False -> has_cap(rest, target)
      }
  }
}
