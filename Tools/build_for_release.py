#!/usr/bin/env python3
"""分别构建 Apple 芯片和 Intel 安装包，用 Developer ID 和 Sparkle 分别签名。"""

import argparse
import os
from pathlib import Path
import plistlib
import subprocess
import tempfile

from macdown_utils import ROOT_DIR, XCODEBUILD


def run(*args):
    subprocess.run(args, check=True)


def sign_app(app, identity):
    framework = app / 'Contents/Frameworks/Sparkle.framework'
    sparkle = framework / 'Versions/B'
    cli = app / 'Contents/SharedSupport/bin/macdown'
    extension = app / 'Contents/PlugIns/MacDownQuickLook.appex'
    run('codesign', '--force', '--timestamp', '--options', 'runtime',
        '--entitlements', 'MacDownQuickLook/MacDownQuickLook.entitlements',
        '--sign', identity, extension)
    for target in (sparkle / 'XPCServices/Downloader.xpc',
                   sparkle / 'XPCServices/Installer.xpc',
                   sparkle / 'Autoupdate', sparkle / 'Updater.app',
                   framework, cli, app):
        run('codesign', '--force', '--timestamp', '--options', 'runtime',
            '--sign', identity, target)
    run('codesign', '--verify', '--strict', '--deep', app)


def check_architectures(app, expected):
    # 包含 Quick Look、命令行和 Sparkle 的嵌套程序。跳过脚本和符号链接。
    for path in app.rglob('*'):
        if path.is_symlink() or not path.is_file() or not os.access(path, os.X_OK):
            continue
        if 'Mach-O' not in subprocess.check_output(['file', '-b', path], text=True):
            continue
        archs = subprocess.check_output(['lipo', '-archs', path], text=True).split()
        if set(archs) != expected:
            raise RuntimeError(f'{path}: {archs}, expected {sorted(expected)}')


def package_app(source, app, package, identity, sign_update, arch):
    # Sparkle ships both architectures. Thin its nested helpers before signing.
    run('ditto', '--arch', arch, source, app)
    check_architectures(app, {arch})
    sign_app(app, identity)
    run('ditto', '-c', '-k', '--keepParent', app, package)
    return subprocess.check_output([sign_update, package], text=True).strip()


def package_installer(app, info, image, identity, arch):
    tools = Path('Tools/Installer')
    root = image.parent / arch
    installer = root / 'MacDown+ Installer.app'
    contents = installer / 'Contents'
    resources = contents / 'Resources'
    executable = contents / 'MacOS/MacDownInstaller'
    for folder in (resources, executable.parent, contents / 'Helpers'):
        folder.mkdir(parents=True, exist_ok=True)
    identifier = info['CFBundleIdentifier'] + '.installer'
    # 只编译安装程序需要的图标，保留外观变体和旧系统使用的 ICNS。
    icon = info['CFBundleIconName']
    icon_info = image.parent / 'installer-icon.plist'
    run('xcrun', 'actool', '--platform', 'macosx', '--target-device', 'mac',
        '--minimum-deployment-target', info['LSMinimumSystemVersion'],
        '--app-icon', icon, '--output-partial-info-plist', icon_info,
        '--compile', resources, Path('MacDown') / f'{icon}.icon')
    with icon_info.open('rb') as f:
        metadata = plistlib.load(f)
    for key in ('CFBundleVersion', 'CFBundleShortVersionString', 'LSMinimumSystemVersion'):
        metadata[key] = info[key]
    metadata.update(CFBundleIdentifier=identifier, CFBundleExecutable=executable.name,
                    CFBundlePackageType='APPL', CFBundleName=installer.stem,
                    CFBundleDevelopmentRegion='en', NSHighResolutionCapable=True)
    with (contents / 'Info.plist').open('wb') as f:
        plistlib.dump(metadata, f)
    run('ditto', app, contents / 'Helpers' / app.name)
    for locale in tools.glob('*.lproj'):
        run('ditto', locale, resources / locale.name)
    run('xcrun', 'swiftc', '-O', '-target',
        f"{arch}-apple-macos{info['LSMinimumSystemVersion']}",
        tools / 'Install.swift', tools / 'main.swift', '-o', executable)
    check_architectures(installer, {arch})
    run('codesign', '--force', '--timestamp', '--options', 'runtime', '--sign',
        identity, installer)
    run('codesign', '--verify', '--strict', '--deep', installer)
    run('hdiutil', 'create', '-volname', f'MacDown+ {arch}', '-srcfolder', root,
        '-format', 'UDZO', '-fs', 'HFS+', '-nospotlight', image)
    run('codesign', '--timestamp', '--identifier', f'{identifier}.{arch}.dmg',
        '--sign', identity, image)
    run('codesign', '--verify', '--strict', image)


def build_app(derived, arch):
    run(XCODEBUILD, '-workspace', 'MacDown.xcworkspace', '-scheme', 'MacDown',
        '-configuration', 'Release', '-destination', 'generic/platform=macOS',
        '-derivedDataPath', derived, 'ONLY_ACTIVE_ARCH=NO',
        f'ARCHS={arch}',
        'MP_RUST_INDEX=YES' if arch == 'arm64' else 'MP_RUST_INDEX=NO', 'build')
    source = derived / 'Build/Products/Release/MacDown+.app'
    with (source / 'Contents/Info.plist').open('rb') as f:
        return source, plistlib.load(f)


# Sparkle evaluates the ARM hardware requirement before choosing the first
# compatible item of the same version. Keep this order in both update feeds.
ARCHITECTURES = ('arm64', 'x86_64')


def appcast_item(arch, info, archive, signature):
    version = info['MPDisplayVersion']
    hardware = ('  <sparkle:hardwareRequirements>arm64</sparkle:hardwareRequirements>\n'
                if arch == 'arm64' else '')
    return f"""<item>
  <title>MacDown+ {version}</title>
  <link>https://github.com/HolgerZhang/macdown/releases/tag/v{version}</link>
  <sparkle:minimumSystemVersion>{info['LSMinimumSystemVersion']}</sparkle:minimumSystemVersion>
{hardware}  <enclosure url="https://github.com/HolgerZhang/macdown/releases/download/v{version}/{archive.name}"
             sparkle:version="{info['CFBundleVersion']}" sparkle:shortVersionString="{version}"
             {signature} type="application/octet-stream" />
</item>"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--identity', default='Developer ID Application',
                        help='如有多个 Developer ID，请指定完整的签名证书名称')
    args = parser.parse_args()
    os.chdir(ROOT_DIR)
    build = Path('Build')
    apps = {arch: build_app(build / f'DerivedData-{arch}', arch) for arch in ARCHITECTURES}
    info = apps['arm64'][1]
    for key in ('CFBundleVersion', 'MPDisplayVersion', 'CFBundleIdentifier', 'SUPublicEDKey'):
        if info[key] != apps['x86_64'][1][key]:
            parser.error(f'两份应用的 {key} 不一致，请重新构建。')
    version = info['MPDisplayVersion']
    output = build / version
    archives = {arch: build / f'MacDownPlus-{version}-{arch}.zip' for arch in ARCHITECTURES}
    packages = [path for zip_path in archives.values() for path in (zip_path, zip_path.with_suffix('.dmg'))]
    for path in (output, *packages):
        if path.exists():
            parser.error(f'同版本产物已存在，请先移走需要保留的文件：{path}')

    sparkle = Path('Pods/Sparkle/bin')
    public_key = subprocess.check_output([sparkle / 'generate_keys', '-p'], text=True)
    if public_key.strip() != info['SUPublicEDKey']:
        parser.error('本机钥匙串中的 Sparkle 公钥与应用配置不一致。')

    items = []
    with tempfile.TemporaryDirectory(dir=build) as tmp:
        staging = Path(tmp) / version
        for arch, (source, metadata) in apps.items():
            app = staging / arch / source.name
            app.parent.mkdir(parents=True)
            archive = Path(tmp) / archives[arch].name
            signature = package_app(source, app, archive, args.identity, sparkle / 'sign_update', arch)
            package_installer(app, metadata, archive.with_suffix('.dmg'), args.identity, arch)
            items.append(appcast_item(arch, metadata, archive, signature))
        staging.rename(output)
        for package in packages:
            (Path(tmp) / package.name).rename(package)
    print(*(output / arch / 'MacDown+.app' for arch in ARCHITECTURES), *packages, sep='\n')
    print(*items, sep='\n')


if __name__ == '__main__':
    main()
