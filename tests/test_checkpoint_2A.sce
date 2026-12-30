// The trained networks reproduce the accuracy recorded by the original project at its validated grid.
exec(get_absolute_file_path("test_checkpoint_2A.sce") + "setup.sci", -1); exec(TS_ROOT + "tests/checkpoint.sci", -1);
for id = "Case-2A", checkpoint_parity(id); end
finish();
