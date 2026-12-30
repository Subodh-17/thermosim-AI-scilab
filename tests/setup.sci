// Shared by the tests: loads the project, keeps test runs out of the real history, counts failures.
mode(-1); lines(0); funcprot(0);
exec(get_absolute_file_path("setup.sci") + "../loader.sce", -1);
global TS_RUNS TS_FAIL; TS_RUNS = TMPDIR + "/runs/"; TS_FAIL = 0;

function check(ok, what)
    global TS_FAIL
    if ok then mprintf("  ok    %s\n", what); else TS_FAIL = TS_FAIL + 1; mprintf("  FAIL  %s\n", what); end
endfunction

function near(a, b, rtol, atol, what)
    d = %inf; if a <> [] & b <> [] then d = abs(a - b); end
    if a == [] & b == [] then d = 0; b = 0; end
    check(d <= rtol * abs(b) + atol, msprintf("%s: %s vs %s", what, sci2exp(a, 0), sci2exp(b, 0)));
endfunction

function finish()
    global TS_FAIL
    if TS_FAIL == 0 then mprintf("PASSED\n"); else mprintf("%d FAILED\n", TS_FAIL); end
    exit(min(TS_FAIL, 1));
endfunction
