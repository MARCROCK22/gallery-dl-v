# The V that gallery-dl is built with, as tools/build-v.sh makes it. It has no TCC, and no libgc.a: the
# default options in VFLAGS make it use the C compiler of Nix, and build the garbage collector itself.
{
  lib,
  stdenv,
  makeWrapper,
  v-src,
  vc-src,
}:

stdenv.mkDerivation {
  pname = "v";
  version = v-src.shortRev;
  src = v-src;
  nativeBuildInputs = [ makeWrapper ];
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
    makeWrapper $out/lib/v/v $out/bin/v \
      --prefix PATH : ${lib.makeBinPath [ stdenv.cc ]} \
      --set-default VFLAGS "-cc cc -d use_bundled_libgc"
    runHook postInstall
  '';

  dontFixup = true;

  meta.mainProgram = "v";
}
