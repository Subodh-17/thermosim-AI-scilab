// The trained networks reproduce the accuracy recorded by the original project at its validated grid.
exec(get_absolute_file_path("test_checkpoint_1D.sce") + "setup.sci", -1); exec(TS_ROOT + "tests/checkpoint.sci", -1);
for id = ["Case-0" "Case-1A" "Case-1B"], checkpoint_parity(id); end
finish();
