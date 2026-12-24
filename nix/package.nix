{
  lib,
  stdenv,
  installShellFiles,
  makeWrapper,
  pkg-config,
  python3,
  removeReferencesTo,
  sqlite,
  v,
  # What runs the user's own Python functions, Jinja templates, and yt-dlp.
  pythonEnv ? python3.withPackages (ps: [
    ps.jinja2
    ps.yt-dlp
  ]),
}:

stdenv.mkDerivation {
  pname = "gallery-dl-v";
  version = lib.head (builtins.match ".*version: '([^']+)'.*" (builtins.readFile ../v.mod));

  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../docs/configuration.rst
      ../gallery_dl
      ../main.v
      ../tools/generate
      ../v.mod
    ];
  };

  nativeBuildInputs = [
    installShellFiles
    makeWrapper
    pkg-config
    removeReferencesTo
    v
  ];
  buildInputs = [ sqlite ];

  buildPhase = ''
    runHook preBuild
    export HOME=$TMPDIR VFLAGS=
    v -prod -cc $CC -d executable=false -o gallery-dl .
    # without the -O2 of "fortify", which takes minutes
    NIX_HARDENING_ENABLE= v -gc none -cc $CC -d executable=false -o generate tools/generate
    ./generate . completion man
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dt $out/bin gallery-dl
    # it has the names of V's files, but does not use them
    remove-references-to -t ${v} $out/bin/gallery-dl
    wrapProgram $out/bin/gallery-dl --prefix PATH : ${lib.makeBinPath [ pythonEnv ]}
    installManPage data/man/*
    installShellCompletion --bash data/completion/gallery-dl
    installShellCompletion --fish data/completion/gallery-dl.fish
    installShellCompletion --zsh data/completion/_gallery-dl
    runHook postInstall
  '';

  disallowedReferences = [ v ];

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    test "$($out/bin/gallery-dl --version)" = "$version"
    runHook postInstallCheck
  '';

  meta = {
    description = "Port of gallery-dl to the V programming language";
    homepage = "https://github.com/MARCROCK22/gallery-dl-v";
    license = lib.licenses.gpl2Only;
    mainProgram = "gallery-dl";
  };
}
