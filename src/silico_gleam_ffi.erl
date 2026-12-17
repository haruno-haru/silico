-module(silico_gleam_ffi).

-export([
    nif_status/0,
    capabilities/1,
    format_system/1
]).

nif_status() ->
    #{cpu := Cpu, gpu := Gpu, npu := Npu} = silico:nif_status(),
    {nif_status, Cpu, Gpu, Npu}.

capabilities(MethodTag) ->
    Opts = #{method => decode_method_opt(MethodTag)},
    case silico:capabilities(Opts) of
        {ok, CapsMap} ->
            Pairs = lists:sort(maps:to_list(CapsMap)),
            {ok, [{K, to_cap_val(V)} || {K, V} <- Pairs]};
        {error, Reason} ->
            {error, to_gleam_error(Reason)}
    end.

format_system(MethodTag) ->
    Opts = #{method => decode_method_opt(MethodTag)},
    case silico:format_system(Opts) of
        {ok, Bin} -> {ok, Bin};
        {error, Reason} -> {error, to_gleam_error(Reason)}
    end.

decode_method_opt(auto) -> auto;
decode_method_opt(nif) -> nif;
decode_method_opt(pure_erlang) -> pure_erlang;
decode_method_opt(beam) -> beam.

to_gleam_error({Subsys, nif_not_loaded}) ->
    {nif_not_loaded, atom_to_binary(Subsys, utf8)};
to_gleam_error({Subsys, unsupported_os}) ->
    {unsupported_os, atom_to_binary(Subsys, utf8)};
to_gleam_error({invalid_method, M}) ->
    {invalid_method, iolist_to_binary(io_lib:format("~p", [M]))};
to_gleam_error({Subsys, Reason}) when is_atom(Subsys) ->
    {probe_failed, iolist_to_binary(io_lib:format("~s: ~p", [Subsys, Reason]))};
to_gleam_error(Other) ->
    {probe_failed, iolist_to_binary(io_lib:format("~p", [Other]))}.

to_cap_val(V) when is_binary(V) -> {cap_string, V};
to_cap_val(V) when is_boolean(V) -> {cap_bool, V};
to_cap_val(V) when is_integer(V) -> {cap_int, V};
to_cap_val(V) when is_float(V) -> {cap_float, V};
to_cap_val([H | _] = L) when is_integer(H) -> {cap_int_list, L};
to_cap_val(L) when is_list(L) -> {cap_string_list, L};
to_cap_val(Other) -> {cap_string, iolist_to_binary(io_lib:format("~p", [Other]))}.
