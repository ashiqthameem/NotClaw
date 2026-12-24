use strict; use DynaLoader;
my $lib = DynaLoader::dl_load_file($ARGV[0], 0) or die DynaLoader::dl_error();
my $sym = DynaLoader::dl_find_symbol($lib, "np_main") or die "np_main missing";
my $f = DynaLoader::dl_install_xsub("main::np_main", $sym);
&$f();
