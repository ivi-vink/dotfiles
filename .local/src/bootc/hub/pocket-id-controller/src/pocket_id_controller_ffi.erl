-module(pocket_id_controller_ffi).
-export([random_bytes/1]).

random_bytes(N) -> crypto:strong_rand_bytes(N).
