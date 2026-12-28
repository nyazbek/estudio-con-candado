#!/bin/bash
# Compila Estudio.app en esta carpeta. Necesita solo las herramientas de línea de comandos de Xcode.
set -e
cd "$(dirname "$0")"
swift build -c release --product Estudio
if [ ! -f recursos/Estudio.icns ]; then
  T=$(mktemp -d); swift recursos/icono.swift "$T/Estudio.iconset"; iconutil -c icns "$T/Estudio.iconset" -o recursos/Estudio.icns; rm -rf "$T"
fi
A=.build/Estudio.app
rm -rf "$A"; mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources"
cp .build/release/Estudio "$A/Contents/MacOS/Estudio"
cp recursos/Estudio.icns "$A/Contents/Resources/"
cat > "$A/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.estudio</string>
  <key>CFBundleName</key><string>Estudio</string>
  <key>CFBundleDisplayName</key><string>Estudio</string>
  <key>CFBundleExecutable</key><string>Estudio</string>
  <key>CFBundleIconFile</key><string>Estudio</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleDevelopmentRegion</key><string>es</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSDocumentsFolderUsageDescription</key><string>Para guardar tus notas, si elegís una carpeta de Documentos.</string>
  <key>NSDesktopFolderUsageDescription</key><string>Para guardar tus notas, si elegís una carpeta del Escritorio.</string>
</dict></plist>
P
codesign --force --sign - "$A"
rm -rf Estudio.app; mv "$A" Estudio.app
echo "Listo: $PWD/Estudio.app"
