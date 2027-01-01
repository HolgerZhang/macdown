#!/usr/bin/env python3
"""构建通用包和 Apple Silicon 专用包，用 Developer ID 和 Sparkle 分别签名。"""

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


def package_app(source, app, package, identity, sign_update, arm_only):
    args = ['--arch', 'arm64'] if arm_only else []
    run('ditto', *args, source, app)
    check_architectures(app, {'arm64'} if arm_only else {'arm64', 'x86_64'})
    sign_app(app, identity)
    run('ditto', '-c', '-k', '--keepParent', app, package)
    return subprocess.check_output([sign_update, package], text=True).strip()


def package_installer(app, info, image, identity, arm_only):
    tools = Path('Tools/Installer')
    kind = 'arm64' if arm_only else 'universal'
    root = image.parent / kind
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
    slices = []
    archs = ['arm64'] if arm_only else ['arm64', 'x86_64']
    for arch in archs:
        binary = image.parent / f'installer-{arch}'
        if not binary.exists():
            run('xcrun', 'swiftc', '-O', '-target',
                f"{arch}-apple-macos{info['LSMinimumSystemVersion']}",
                tools / 'Install.swift', tools / 'main.swift', '-o', binary)
        slices.append(binary)
    run('lipo', '-create', *slices, '-output', executable)
    check_architectures(installer, set(archs))
    run('codesign', '--force', '--timestamp', '--options', 'runtime', '--sign',
        identity, installer)
    run('codesign', '--verify', '--strict', '--deep', installer)
    run('hdiutil', 'create', '-volname', f'MacDown+ {kind}', '-srcfolder', root,
        '-format', 'UDZO', '-fs', 'HFS+', '-nospotlight', image)
    run('codesign', '--timestamp', '--identifier', f'{identifier}.{kind}.dmg',
        '--sign', identity, image)
    run('codesign', '--verify', '--strict', image)


def build_app(derived, arm_only):
    # The Apple silicon build includes a Rust object absent from both Universal slices.
    run(XCODEBUILD, '-workspace', 'MacDown.xcworkspace', '-scheme', 'MacDown',
        '-configuration', 'Release', '-destination', 'generic/platform=macOS',
        '-derivedDataPath', derived, 'ONLY_ACTIVE_ARCH=NO',
        'ARCHS=arm64' if arm_only else 'ARCHS=arm64 x86_64',
        'MP_RUST_INDEX=YES' if arm_only else 'MP_RUST_INDEX=NO', 'build')
    source = derived / 'Build/Products/Release/MacDown+.app'
    with (source / 'Contents/Info.plist').open('rb') as f:
        return source, plistlib.load(f)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--identity', default='Developer ID Application',
                        help='如有多个 Developer ID，请指定完整的签名证书名称')
    args = parser.parse_args()
    os.chdir(ROOT_DIR)
    build = Path('Build')
    source, info = build_app(build / 'DerivedData', arm_only=False)
    arm_source, arm_info = build_app(build / 'DerivedData-arm64', arm_only=True)
    for key in ('CFBundleVersion', 'MPDisplayVersion', 'CFBundleIdentifier', 'SUPublicEDKey'):
        if info[key] != arm_info[key]:
            parser.error(f'两份应用的 {key} 不一致，请重新构建。')
    version = info['MPDisplayVersion']
    output = build / version
    archive = build / f'MacDownPlus-{version}-universal.zip'
    arm_archive = build / f'MacDownPlus-{version}-arm64.zip'
    image, arm_image = archive.with_suffix('.dmg'), arm_archive.with_suffix('.dmg')
    packages = (archive, arm_archive, image, arm_image)
    for path in (output, *packages):
        if path.exists():
            parser.error(f'同版本产物已存在，请先移走需要保留的文件：{path}')

    sparkle = Path('Pods/Sparkle/bin')
    public_key = subprocess.check_output([sparkle / 'generate_keys', '-p'], text=True)
    if public_key.strip() != info['SUPublicEDKey']:
        parser.error('本机钥匙串中的 Sparkle 公钥与应用配置不一致。')

    with tempfile.TemporaryDirectory(dir=build) as tmp:
        staging = Path(tmp) / version
        (staging / 'arm64').mkdir(parents=True)
        signer = sparkle / 'sign_update'
        signature = package_app(source, staging / source.name, Path(tmp) / archive.name,
                                args.identity, signer, arm_only=False)
        arm_signature = package_app(arm_source, staging / 'arm64' / source.name,
                                    Path(tmp) / arm_archive.name, args.identity,
                                    signer, arm_only=True)
        package_installer(staging / source.name, info, Path(tmp) / image.name,
                          args.identity, arm_only=False)
        package_installer(staging / 'arm64' / source.name, arm_info, Path(tmp) / arm_image.name,
                          args.identity, arm_only=True)
        staging.rename(output)
        for package in packages:
            (Path(tmp) / package.name).rename(package)
    print(output / source.name, output / 'arm64' / source.name, *packages, sep='\n')
    # 两种架构共用更新源。通用包适用于全部客户端，arm64 包供单独下载。
    print(f'{arm_archive.name} {arm_signature}')
    print(f"""<item>
  <title>MacDown+ {version}</title>
  <sparkle:minimumSystemVersion>{info['LSMinimumSystemVersion']}</sparkle:minimumSystemVersion>
  <enclosure url="https://github.com/HolgerZhang/macdown/releases/download/v{version}/{archive.name}"
             sparkle:version="{info['CFBundleVersion']}" sparkle:shortVersionString="{version}"
             {signature} type="application/octet-stream" />
</item>""")


if __name__ == '__main__':
    main()
