defmodule Silico.Types do
  @moduledoc """
  Structured types returned by `Silico`.
  """

  defmodule Probe do
    @moduledoc "Top-level orchestration status for a unified system probe."
    @enforce_keys [:complete]
    defstruct [:complete, warnings: []]

    @type t :: %__MODULE__{
            complete: boolean(),
            warnings: [String.t()]
          }
  end

  defmodule Host do
    @moduledoc "Merged host metadata combining CPU host info and OS kernel release."
    @enforce_keys [:os, :arch, :endian, :ptr_bits]
    defstruct [
      :os,
      :arch,
      :endian,
      :ptr_bits,
      :brand,
      :vendor,
      :libc_abi,
      :kernel_release
    ]

    @type t :: %__MODULE__{
            os: atom(),
            arch: atom(),
            endian: :little | :big,
            ptr_bits: 32 | 64,
            brand: String.t() | nil,
            vendor: String.t() | nil,
            libc_abi: String.t() | nil,
            kernel_release: String.t() | nil
          }
  end

  defmodule System do
    @moduledoc """
    Unified hardware snapshot containing CPU topology plus optional live GPU
    and NPU discovery snapshots.
    """
    @derive {Inspect, except: [:raw_erlang]}
    @enforce_keys [:vsn, :probe, :host, :cpu]
    defstruct [:vsn, :probe, :host, :cpu, :gpu, :npu, raw_erlang: nil]

    @type t :: %__MODULE__{
            vsn: pos_integer(),
            probe: Probe.t(),
            host: Host.t(),
            cpu: Silico.CPU.Types.Topology.t(),
            gpu: Silico.GPU.Types.Snapshot.t() | nil,
            npu: Silico.NPU.Types.Snapshot.t() | nil,
            raw_erlang: map() | nil
          }
  end
end

if Code.ensure_loaded?(Jason.Encoder) do
  for mod <- [Silico.Types.Probe, Silico.Types.Host] do
    defimpl Jason.Encoder, for: mod do
      def encode(struct, opts) do
        struct |> Map.from_struct() |> Jason.Encode.map(opts)
      end
    end
  end

  defimpl Jason.Encoder, for: Silico.Types.System do
    def encode(sys, opts) do
      sys
      |> Map.from_struct()
      |> Map.delete(:raw_erlang)
      |> Jason.Encode.map(opts)
    end
  end
end

if Code.ensure_loaded?(JSON.Encoder) do
  for mod <- [Silico.Types.Probe, Silico.Types.Host] do
    defimpl JSON.Encoder, for: mod do
      def encode(struct, encoder) do
        struct |> Map.from_struct() |> encoder.(encoder)
      end
    end
  end

  defimpl JSON.Encoder, for: Silico.Types.System do
    def encode(sys, encoder) do
      sys
      |> Map.from_struct()
      |> Map.delete(:raw_erlang)
      |> encoder.(encoder)
    end
  end
end
