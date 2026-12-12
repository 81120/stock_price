-module(gold_jobs_tests).

-include_lib("eunit/include/eunit.hrl").
-import_record(gold_types, [premium]).

build_premium_test() ->
    {module, _} = code:ensure_loaded(gold_types),
    Premium = gold_jobs:build_premium(3000.0, 2940.0, 123),

    ?assertEqual(123, Premium#premium.t),
    ?assertEqual(3000.0, Premium#premium.xaut),
    ?assertEqual(2940.0, Premium#premium.spot),
    ?assertEqual(60.0, Premium#premium.premium),
    ?assert(abs(Premium#premium.premium_pct - 60.0 / 2940.0 * 100.0) < 1.0e-9).

build_premium_zero_spot_test() ->
    {module, _} = code:ensure_loaded(gold_types),
    Premium = gold_jobs:build_premium(3000.0, 0.0, 123),

    ?assertEqual(3000.0, Premium#premium.premium),
    ?assertEqual(0.0, Premium#premium.premium_pct).
