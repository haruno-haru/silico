-module(silico_tests).

-include_lib("eunit/include/eunit.hrl").

live_host_system_probe_test() ->
    Status = silico:nif_status(),
    ?assert(is_boolean(maps:get(cpu, Status))),
    ?assert(is_boolean(maps:get(gpu, Status))),
    ?assert(is_boolean(maps:get(npu, Status))),

    {ok, Sys} = silico:system(),
    #{vsn := 1, probe := Probe, host := Host, cpu := Cpu} = Sys,
    ?assert(is_boolean(maps:get(complete, Probe))),
    ?assert(is_list(maps:get(warnings, Probe))),
    ?assert(is_atom(maps:get(os, Host))),
    ?assert(is_atom(maps:get(arch, Host))),
    ?assert(maps:is_key(topology, Cpu)),

    %% On Linux and macOS, GPU and NPU sub-snapshots are present and kernel_release is merged into host.
    case os:type() of
        {unix, Os} when Os =:= linux; Os =:= darwin ->
            ?assert(maps:is_key(gpu, Sys)),
            ?assert(maps:is_key(npu, Sys)),
            ?assert(maps:is_key(kernel_release, Host));
        _ ->
            ok
    end,

    %% Capabilities merge cleanly with zero key overlap across CPU, GPU, and NPU.
    {ok, Caps} = silico:capabilities(Sys),
    {ok, CpuCaps} = silico_cpu:capabilities(Cpu),
    ?assert(maps:is_key(<<"cpu.arch">>, Caps)),
    case {maps:find(gpu, Sys), maps:find(npu, Sys)} of
        {{ok, Gpu}, {ok, Npu}} ->
            {ok, GpuCaps} = silico_gpu:capabilities(Gpu),
            {ok, NpuCaps} = silico_npu:capabilities(Npu),
            ?assertEqual(
                map_size(CpuCaps) + map_size(GpuCaps) + map_size(NpuCaps),
                map_size(Caps)
            ),
            ?assert(maps:is_key(<<"gpu.count">>, Caps)),
            ?assert(maps:is_key(<<"npu.count">>, Caps));
        _ ->
            ok
    end,

    {ok, Summary} = silico:format_system(Sys),
    ?assert(is_binary(Summary)),
    ?assert(binary:match(Summary, <<"Silico.CPU">>) =/= nomatch),
    ?assert(binary:match(Summary, <<"Silico.GPU">>) =/= nomatch),
    ?assert(binary:match(Summary, <<"Silico.NPU">>) =/= nomatch),

    %% OTP 27+ stdlib json:encode/1 compatibility.
    case erlang:function_exported(json, encode, 1) of
        true ->
            Encoded = iolist_to_binary(json:encode(Sys)),
            ?assert(byte_size(Encoded) > 50),
            ?assertEqual(nomatch, binary:match(Encoded, <<"undefined">>));
        false ->
            ok
    end.

beam_method_and_option_validation_test() ->
    {ok, BeamSys} = silico:system(#{method => beam}),
    ?assertEqual(false, maps:get(complete, maps:get(probe, BeamSys))),
    ?assertEqual(
        [<<"gpu_probe_skipped:beam_method">>, <<"npu_probe_skipped:beam_method">>],
        maps:get(warnings, maps:get(probe, BeamSys))
    ),
    ?assertNot(maps:is_key(gpu, BeamSys)),
    ?assertNot(maps:is_key(npu, BeamSys)),
    ?assertEqual(beam, maps:get(method, maps:get(probe, maps:get(cpu, BeamSys)))),

    {ok, BeamCaps} = silico:capabilities(BeamSys),
    ?assert(maps:is_key(<<"cpu.arch">>, BeamCaps)),
    ?assertNot(maps:is_key(<<"gpu.count">>, BeamCaps)),
    ?assertNot(maps:is_key(<<"npu.count">>, BeamCaps)),

    {ok, BeamSummary} = silico:format_system(BeamSys),
    ?assert(binary:match(BeamSummary, <<"Silico.GPU (unavailable)">>) =/= nomatch),
    ?assert(binary:match(BeamSummary, <<"Silico.NPU (unavailable)">>) =/= nomatch),

    %% Strict option validation
    ?assertMatch({error, {unknown_options, [extra]}}, silico:system(#{extra => 1})),
    ?assertMatch({error, {invalid_method, bogus}}, silico:system(#{method => bogus})),
    ?assertMatch({error, {invalid_option, {force_refresh, yes}}}, silico:system(#{force_refresh => yes})).

compose_partial_unavailability_and_kernel_release_test() ->
    CpuTopo = silico_cpu:normalize_raw(#{
        os => linux,
        arch => aarch64,
        endian => little,
        ptr_bits => 64,
        logical_cpus => 4,
        physical_cores => 4,
        beam_cpus => [#{id => I, online => true, schedulable => true, package_id => 0, core_id => I} || I <- [0, 1, 2, 3]]
    }, pure_erlang),
    NpuSnap = silico_npu:normalize_raw(#{
        os => linux,
        arch => aarch64,
        kernel_release => <<"6.18.0">>,
        complete => true,
        warnings => [],
        raw_devices => []
    }, pure_erlang),
    GpuIncomplete = silico_gpu:normalize_raw(#{
        os => linux,
        arch => aarch64,
        kernel_release => <<"6.18.0">>,
        complete => false,
        warnings => [<<"sysfs_dir_unreadable:drm">>],
        raw_devices => []
    }, pure_erlang),

    %% 1. GPU unavailable + NPU ok -> kernel_release falls back to NPU, complete=false, warning recorded.
    Sys1 = silico:compose(CpuTopo, {error, unsupported_os}, {ok, NpuSnap}),
    ?assertEqual(false, maps:get(complete, maps:get(probe, Sys1))),
    ?assertEqual([<<"gpu_probe_unavailable:unsupported_os">>], maps:get(warnings, maps:get(probe, Sys1))),
    ?assertEqual(<<"6.18.0">>, maps:get(kernel_release, maps:get(host, Sys1))),
    ?assertNot(maps:is_key(gpu, Sys1)),
    ?assert(maps:is_key(npu, Sys1)),
    {ok, Caps1} = silico:capabilities(Sys1),
    ?assertNot(maps:is_key(<<"gpu.count">>, Caps1)),
    ?assertEqual(0, maps:get(<<"npu.count">>, Caps1)),

    %% 2. GPU incomplete propagates complete=false to top-level system probe.
    Sys2 = silico:compose(CpuTopo, {ok, GpuIncomplete}, {ok, NpuSnap}),
    ?assertEqual(false, maps:get(complete, maps:get(probe, Sys2))),
    ?assertEqual([], maps:get(warnings, maps:get(probe, Sys2))),
    ?assert(maps:is_key(gpu, Sys2)),
    ?assert(maps:is_key(npu, Sys2)).
