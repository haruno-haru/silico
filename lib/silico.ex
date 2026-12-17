defmodule Silico do
  @moduledoc """
  Unified read-only CPU, GPU, and NPU hardware topology and capabilities
  introspection for the BEAM.

  `silico` is a thin, zero-NIF umbrella package composing `silico_cpu`,
  `silico_gpu`, and `silico_npu` for Erlang (`:silico`), Elixir (`Silico`),
  and Gleam (`silico/system`).

  ## Probing Semantics

  - `system/0,1` reuses `Silico.CPU`'s per-method cache by default (pass
    `force_refresh: true` to force a fresh CPU probe) and always probes
    `Silico.GPU` and `Silico.NPU` live.
  - Under `:auto` (default), if GPU or NPU probing is unsupported on the host OS
    (such as Wasm or non-Linux/macOS platforms), `gpu` and/or `npu` degrade
    cleanly to `nil` with top-level warnings and `probe.complete == false` while
    CPU topology still succeeds.
  - Under `:beam`, GPU and NPU probes are skipped cleanly (`nil`) and CPU uses
    the sandbox-safe BEAM fallback.
  - Under explicit `:nif` or `:pure_erlang`, any subsystem failure returns
    `{:error, {subsystem, reason}}`.
  - Returned sub-snapshots (`sys.cpu`, `sys.gpu`, `sys.npu`) are untouched native
    structs that can be passed directly into `Silico.CPU`, `Silico.GPU`, and
    `Silico.NPU` helpers.
  """

  alias Silico.Types.{Host, Probe, System}

  @type opt ::
          {:method, :auto | :nif | :pure_erlang | :beam}
          | {:force_refresh, boolean()}

  @doc "Returns per-subsystem NIF load status (`%{cpu: bool, gpu: bool, npu: bool}`)."
  @spec nif_status() :: %{cpu: boolean(), gpu: boolean(), npu: boolean()}
  def nif_status do
    :silico.nif_status()
  end

  @doc "Probes host CPU topology plus live GPU and NPU devices."
  @spec system([opt()]) :: {:ok, System.t()} | {:error, term()}
  def system(opts \\ []) when is_list(opts) do
    with {:ok, erl_opts} <- normalize_opts(opts),
         {:ok, erl_map} <- :silico.system(erl_opts) do
      {:ok, from_erlang(erl_map)}
    end
  end

  @doc "Bang variant of `system/1`."
  @spec system!([opt()]) :: System.t()
  def system!(opts \\ []) do
    case system(opts) do
      {:ok, sys} -> sys
      {:error, reason} -> raise RuntimeError, "Silico system probe failed: #{inspect(reason)}"
    end
  end

  @doc """
  Projects a `%Silico.Types.System{}` snapshot (or fresh probe) into a single
  disjoint capability map merging `Silico.CPU`, `Silico.GPU`, and `Silico.NPU`
  namespaces (`"cpu.*"`, `"topology.*"`, `"mem.*"`, `"abi.*"`, `"gpu.*"`, `"npu.*"`).
  """
  @spec capabilities(System.t() | [opt()]) :: {:ok, %{String.t() => term()}} | {:error, term()}
  def capabilities(arg \\ [])

  def capabilities(%System{raw_erlang: raw}) when is_map(raw),
    do: :silico.capabilities(raw)

  def capabilities(opts) when is_list(opts) do
    with {:ok, erl_opts} <- normalize_opts(opts) do
      :silico.capabilities(erl_opts)
    end
  end

  @doc "Formats CPU, GPU, and NPU hardware summaries as a human-readable multi-section string."
  @spec format_system(System.t() | [opt()]) :: {:ok, String.t()} | {:error, term()}
  def format_system(arg \\ [])

  def format_system(%System{raw_erlang: raw}) when is_map(raw),
    do: :silico.format_system(raw)

  def format_system(opts) when is_list(opts) do
    with {:ok, erl_opts} <- normalize_opts(opts) do
      :silico.format_system(erl_opts)
    end
  end

  @doc "Converts a normalized `:silico` Erlang map into a `%Silico.Types.System{}` struct."
  @spec from_erlang(map()) :: System.t()
  def from_erlang(%{vsn: vsn, probe: probe, host: host, cpu: cpu} = raw) do
    %System{
      vsn: vsn,
      probe: %Probe{
        complete: probe.complete,
        warnings: Map.get(probe, :warnings, [])
      },
      host: %Host{
        os: host.os,
        arch: host.arch,
        endian: host.endian,
        ptr_bits: host.ptr_bits,
        brand: u(Map.get(host, :brand)),
        vendor: u(Map.get(host, :vendor)),
        libc_abi: u(Map.get(host, :libc_abi)),
        kernel_release: u(Map.get(host, :kernel_release))
      },
      cpu: Silico.CPU.from_erlang(cpu),
      gpu: maybe_convert(Map.get(raw, :gpu), &Silico.GPU.from_erlang/1),
      npu: maybe_convert(Map.get(raw, :npu), &Silico.NPU.from_erlang/1),
      raw_erlang: raw
    }
  end

  defp normalize_opts(opts) do
    case Keyword.validate(opts, method: :auto, force_refresh: false) do
      {:ok, valid} ->
        {:ok, Map.new(valid)}

      {:error, bad_keys} ->
        {:error, {:unknown_options, bad_keys |> Enum.uniq() |> Enum.sort()}}
    end
  end

  defp maybe_convert(nil, _fun), do: nil
  defp maybe_convert(:undefined, _fun), do: nil
  defp maybe_convert(map, fun) when is_map(map), do: fun.(map)

  defp u(:undefined), do: nil
  defp u(val), do: val
end
