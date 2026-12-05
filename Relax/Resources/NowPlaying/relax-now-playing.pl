# Relax: 읽기 모듈(RelaxNowPlaying.dylib)을 애플이 서명한 perl 안에서 불러 함수 하나를 실행한다.
#   perl relax-now-playing.pl <모듈 경로> relax_stream
#   RELAX_COMMAND=2 perl relax-now-playing.pl <모듈 경로> relax_command
use strict;
use DynaLoader;
my ($path, $name) = @ARGV;
my $lib = DynaLoader::dl_load_file($path, 0) or die "load failed: " . DynaLoader::dl_error() . "\n";
my $symbol = DynaLoader::dl_find_symbol($lib, $name) or die "symbol not found: $name\n";
DynaLoader::dl_install_xsub("main::relax_entry", $symbol);
relax_entry();
