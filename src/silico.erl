-module(silico).

-export([
    system/0,
    system/1,
    capabilities/0,
    capabilities/1,
    format_system/0,
    format_system/1,
    nif_status/0,
    compose/3
]).

-define(SNAPSHOT_VSN, 1).

-type method_opt() :: auto | nif | pure_erlang | beam.
-type opts() :: #{method => method_opt(), force_refresh => boolean()}.

-spec nif_status() -> #{cpu := boolean(), gpu := boolean(), npu := boolean()}.
nif_status() ->
    #{
        cpu => silico_cpu:nif_loaded(),
        gpu => silico_gpu:nif_loaded(),
        npu => silico_npu:nif_loaded()
    }.

-spec system() -> {ok, map()} | {error, term()}.
system() ->
    system(#{}).

-spec system(opts()) -> {ok, map()} | {error, term()}.
system(Opts) when is_map(Opts) ->
    case validate_opts(Opts) of
        {ok, Method, Force} ->
            do_system(Method, Force);
        {error, _} = Err ->
            Err
    end.

-spec capabilities() -> {ok, map()} | {error, term()}.
capabilities() ->
    capabilities(#{}).

-spec capabilities(map()) -> {ok, map()} | {error, term()}.
capabilities(#{vsn := _, probe := _, host := _, cpu := Cpu} = Sys) ->
    {ok, CpuCaps} = silico_cpu:capabilities(Cpu),
    GpuCaps =
        case maps:find(gpu, Sys) of
            {ok, Gpu} ->
                {ok, GC} = silico_gpu:capabilities(Gpu),
                GC;
            error ->
                #{}
        end,
    NpuCaps =
        case maps:find(npu, Sys) of
            {ok, Npu} ->
                {ok, NC} = silico_npu:capabilities(Npu),
                NC;
            error ->
                #{}
        end,
    {ok, maps:merge(maps:merge(CpuCaps, GpuCaps), NpuCaps)};
capabilities(Opts) when is_map(Opts) ->
    case system(Opts) of
        {ok, Sys} -> capabilities(Sys);
        Err -> Err
    end.

-spec format_system() -> {ok, binary()} | {error, term()}.
format_system() ->
    format_system(#{}).

-spec format_system(map()) -> {ok, binary()} | {error, term()}.
format_system(#{vsn := _, probe := _, host := _, cpu := Cpu} = Sys) ->
    {ok, CpuBin} = silico_cpu:format_topology(Cpu),
    GpuBin =
        case maps:find(gpu, Sys) of
            {ok, Gpu} ->
                {ok, GB} = silico_gpu:format_devices(Gpu),
                GB;
            error ->
                <<"Silico.GPU (unavailable)\n">>
        end,
    NpuBin =
        case maps:find(npu, Sys) of
            {ok, Npu} ->
                {ok, NB} = silico_npu:format_devices(Npu),
                NB;
            error ->
                <<"Silico.NPU (unavailable)\n">>
        end,
    Sections = [trim_trailing_newlines(B) || B <- [CpuBin, GpuBin, NpuBin]],
    {ok, iolist_to_binary([lists:join(<<"\n\n">>, Sections), <<"\n">>])};
format_system(Opts) when is_map(Opts) ->
    case system(Opts) of
        {ok, Sys} -> format_system(Sys);
        Err -> Err
    end.

-spec compose(
    map(),
    {ok, map()} | {skipped, binary()} | {error, term()},
    {ok, map()} | {skipped, binary()} | {error, term()}
) -> map().
compose(#{host := CpuHost} = CpuTopo, GpuRes, NpuRes) ->
    {GpuOpt, GpuComplete, GpuWarns} = extract_subsystem(gpu, GpuRes),
    {NpuOpt, NpuComplete, NpuWarns} = extract_subsystem(npu, NpuRes),
    KernelRelease = first_kernel_release([GpuOpt, NpuOpt]),
    Host =
        case KernelRelease of
            undefined -> CpuHost;
            KR -> CpuHost#{kernel_release => KR}
        end,
    Complete = GpuComplete andalso NpuComplete,
    Warnings = lists:usort(GpuWarns ++ NpuWarns),
    Sys0 = #{
        vsn => ?SNAPSHOT_VSN,
        probe => #{
            complete => Complete,
            warnings => Warnings
        },
        host => Host,
        cpu => CpuTopo
    },
    Sys1 = maybe_put(Sys0, gpu, GpuOpt),
    maybe_put(Sys1, npu, NpuOpt).

%% ---------------- Internal Dispatch & Validation ----------------

do_system(Method, Force) ->
    CpuOpts = #{method => Method, force_refresh => Force},
    case silico_cpu:topology(CpuOpts) of
        {error, Reason} ->
            {error, {cpu, Reason}};
        {ok, CpuTopo} ->
            case Method of
                beam ->
                    {ok, compose(
                        CpuTopo,
                        {skipped, <<"gpu_probe_skipped:beam_method">>},
                        {skipped, <<"npu_probe_skipped:beam_method">>}
                    )};
                auto ->
                    GpuRes = silico_gpu:probe(#{method => auto}),
                    NpuRes = silico_npu:probe(#{method => auto}),
                    {ok, compose(CpuTopo, GpuRes, NpuRes)};
                StrictMethod ->
                    case silico_gpu:probe(#{method => StrictMethod}) of
                        {error, GpuErr} ->
                            {error, {gpu, GpuErr}};
                        {ok, _} = GpuOk ->
                            case silico_npu:probe(#{method => StrictMethod}) of
                                {error, NpuErr} ->
                                    {error, {npu, NpuErr}};
                                {ok, _} = NpuOk ->
                                    {ok, compose(CpuTopo, GpuOk, NpuOk)}
                            end
                    end
            end
    end.

extract_subsystem(_Name, {ok, #{probe := #{complete := C}} = Snap}) ->
    {Snap, C =:= true, []};
extract_subsystem(_Name, {ok, Snap}) when is_map(Snap) ->
    {Snap, true, []};
extract_subsystem(_Name, {skipped, Warn}) when is_binary(Warn) ->
    {undefined, false, [Warn]};
extract_subsystem(Name, {error, Reason}) ->
    Prefix = atom_to_binary(Name, utf8),
    ReasonBin = format_reason_tag(Reason),
    {undefined, false, [<<Prefix/binary, "_probe_unavailable:", ReasonBin/binary>>]}.

format_reason_tag(A) when is_atom(A) ->
    atom_to_binary(A, utf8);
format_reason_tag(B) when is_binary(B), byte_size(B) > 0 ->
    B;
format_reason_tag(Other) ->
    iolist_to_binary(io_lib:format("~p", [Other])).

first_kernel_release([]) ->
    undefined;
first_kernel_release([#{host := #{kernel_release := KR}} | _]) when is_binary(KR), byte_size(KR) > 0 ->
    KR;
first_kernel_release([_ | Rest]) ->
    first_kernel_release(Rest).

validate_opts(Opts) ->
    Unknown = lists:sort([K || K <- maps:keys(Opts), K =/= method, K =/= force_refresh]),
    case Unknown of
        [_ | _] ->
            {error, {unknown_options, Unknown}};
        [] ->
            Method = maps:get(method, Opts, auto),
            Force = maps:get(force_refresh, Opts, false),
            case validate_method(Method) of
                ok ->
                    case is_boolean(Force) of
                        true -> {ok, Method, Force};
                        false -> {error, {invalid_option, {force_refresh, Force}}}
                    end;
                Err ->
                    Err
            end
    end.

validate_method(auto) -> ok;
validate_method(nif) -> ok;
validate_method(pure_erlang) -> ok;
validate_method(beam) -> ok;
validate_method(Other) -> {error, {invalid_method, Other}}.

trim_trailing_newlines(Bin) ->
    Size = byte_size(Bin),
    trim_trailing_newlines(Bin, Size).

trim_trailing_newlines(_Bin, 0) ->
    <<>>;
trim_trailing_newlines(Bin, N) ->
    case binary:at(Bin, N - 1) of
        C when C =:= $\n; C =:= $\r -> trim_trailing_newlines(Bin, N - 1);
        _ -> binary:part(Bin, 0, N)
    end.

maybe_put(Map, _K, undefined) -> Map;
maybe_put(Map, K, V) -> Map#{K => V}.
