# Loads ClaudeBar's now-playing adapter into Apple's own perl (see NowPlayingAdapter.m for why).
use strict;
use warnings;
use DynaLoader;
my $lib = DynaLoader::dl_load_file($ARGV[0], 0) or die "cannot load adapter\n";
my $sym = DynaLoader::dl_find_symbol($lib, "claudebar_stream") or die "adapter symbol missing\n";
DynaLoader::dl_install_xsub("main::claudebar_stream", $sym);
claudebar_stream();
