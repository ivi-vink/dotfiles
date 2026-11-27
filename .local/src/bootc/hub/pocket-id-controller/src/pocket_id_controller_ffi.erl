-module(pocket_id_controller_ffi).
-export([notify/1, random_bytes/1]).

%% sd_notify(3): send State (e.g. <<"READY=1">>) to $NOTIFY_SOCKET, if set.
notify(State) ->
    case os:getenv("NOTIFY_SOCKET") of
        false -> nil;
        Path ->
            Addr = case Path of
                [$@ | Abstract] -> <<0, (list_to_binary(Abstract))/binary>>;
                _ -> list_to_binary(Path)
            end,
            {ok, Socket} = socket:open(local, dgram, default),
            ok = socket:sendto(Socket, State, #{family => local, path => Addr}),
            socket:close(Socket),
            nil
    end.

random_bytes(N) -> crypto:strong_rand_bytes(N).
