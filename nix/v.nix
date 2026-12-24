# The V that gallery-dl is built with, as tools/build-v.sh makes it. It has no TCC and no libgc.a: programs
# need `-cc cc`, and either `-prod` or `-gc none`.
{
  stdenv,
  v-src,
  vc-src,
}:

stdenv.mkDerivation {
  pname = "v";
  version = v-src.shortRev;
  src = v-src;
  # it compiles with -O2, which takes minutes for each of the three
  hardeningDisable = [ "fortify" ];

  buildPhase = ''
    runHook preBuild
    export HOME=$TMPDIR
    sh ./cmd/tools/vc_compat.sh ${vc-src}/v.c $CC -DCUSTOM_DEFINE_v1_fallback -std=c99 -w -o v1 -- -lm -lpthread
    ./v1 -no-parallel -cc $CC -o v2 -gc none cmd/v
    ./v2 -nocache -cc $CC -o v -gc none cmd/v
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out/bin $out/lib/v
    cp -r v v.mod cmd thirdparty vlib $out/lib/v
    ln -s $out/lib/v/v $out/bin/v
    runHook postInstall
  '';

  dontFixup = true;
}
