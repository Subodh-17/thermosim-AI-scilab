// Loads every THERMOSIM function: exec("loader.sce", -1)
global TS_ROOT
TS_ROOT = get_absolute_file_path("loader.sce");
for ts_f = ["physics" "conservation" "reference" "pinn" "newton" "domain_decomp" "validation" "identify" "backend" "benchmark" "gui" "gui_results" "gui_tools"]
    if isfile(TS_ROOT + "macros/" + ts_f + ".sci") then exec(TS_ROOT + "macros/" + ts_f + ".sci", -1); end
end
clear ts_f
