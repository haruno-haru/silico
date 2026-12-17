defmodule SilicoTest do
  use ExUnit.Case, async: true

  alias Silico.Types.{Host, Probe, System}

  test "probes unified system snapshot, disjoint capabilities, formatting, and JSON" do
    status = Silico.nif_status()
    assert is_boolean(status.cpu)
    assert is_boolean(status.gpu)
    assert is_boolean(status.npu)

    assert {:ok, %System{vsn: 1} = sys} = Silico.system()
    assert %Probe{complete: complete, warnings: warnings} = sys.probe
    assert is_boolean(complete)
    assert is_list(warnings)
    assert %Host{} = sys.host
    assert %Silico.CPU.Types.Topology{} = sys.cpu

    # Native sub-snapshots work directly with their own packages.
    assert {:ok, cpu_caps} = Silico.CPU.capabilities(sys.cpu)

    if match?({:unix, os} when os in [:linux, :darwin], :os.type()) do
      assert %Silico.GPU.Types.Snapshot{} = sys.gpu
      assert %Silico.NPU.Types.Snapshot{} = sys.npu
      assert is_binary(sys.host.kernel_release)

      assert {:ok, gpu_caps} = Silico.GPU.capabilities(sys.gpu)
      assert {:ok, npu_caps} = Silico.NPU.capabilities(sys.npu)
      assert {:ok, caps} = Silico.capabilities(sys)
      assert map_size(caps) == map_size(cpu_caps) + map_size(gpu_caps) + map_size(npu_caps)
    end

    assert {:ok, summary} = Silico.format_system(sys)
    assert summary =~ "Silico.CPU"
    assert summary =~ "Silico.GPU"
    assert summary =~ "Silico.NPU"

    refute inspect(sys) =~ "raw_erlang"

    if Code.ensure_loaded?(Jason) do
      encoded = Jason.encode!(sys)
      refute encoded =~ "raw_erlang"
      decoded = Jason.decode!(encoded)
      assert decoded["vsn"] == 1
      assert is_map(decoded["cpu"])
    end

    if Code.ensure_loaded?(JSON) do
      encoded = JSON.encode!(sys)
      refute encoded =~ "raw_erlang"
      decoded = JSON.decode!(encoded)
      assert decoded["vsn"] == 1
      assert is_map(decoded["cpu"])
    end
  end

  test "supports :pure_erlang, :beam degradation, system!/1, and strict option validation" do
    assert %System{vsn: 1} = Silico.system!(method: :pure_erlang, force_refresh: true)

    assert {:ok, %System{gpu: nil, npu: nil, probe: %Probe{complete: false, warnings: warns}}} =
             Silico.system(method: :beam)

    assert "gpu_probe_skipped:beam_method" in warns
    assert "npu_probe_skipped:beam_method" in warns

    assert {:error, {:unknown_options, [:bogus]}} = Silico.system(bogus: true)
    assert {:error, {:invalid_method, :bogus}} = Silico.system(method: :bogus)
  end
end
