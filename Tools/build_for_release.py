#!/usr/bin/env python3
"""构建本地通用包，用 Developer ID 和 Sparkle 分别签名。"""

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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--identity', default='Developer ID Application',
                        help='如有多个 Developer ID，请指定完整的签名证书名称')
    args = parser.parse_args()
    os.chdir(ROOT_DIR)
    build = Path('Build')
    derived = build / 'DerivedData'
    run(XCODEBUILD, '-workspace', 'MacDown.xcworkspace', '-scheme', 'MacDown',
        '-configuration', 'Release', '-destination', 'generic/platform=macOS',
        '-derivedDataPath', derived, 'build')
    source = derived / 'Build/Products/Release/MacDown+.app'
    with (source / 'Contents/Info.plist').open('rb') as f:
        info = plistlib.load(f)
    version = info['MPDisplayVersion']
    output = build / version
    archive = build / f'MacDownPlus-{version}-universal.zip'
    if output.exists() or archive.exists():
        parser.error(f'请先移走需要保留的同版本产物，输出路径为 {output} 和 {archive}')

    sparkle = Path('Pods/Sparkle/bin')
    public_key = subprocess.check_output([sparkle / 'generate_keys', '-p'], text=True)
    if public_key.strip() != info['SUPublicEDKey']:
        parser.error('本机钥匙串中的 Sparkle 公钥与应用配置不一致。')

    with tempfile.TemporaryDirectory(dir=build) as tmp:
        app = Path(tmp) / source.name
        run('ditto', source, app)
        sign_app(app, args.identity)
        package = Path(tmp) / archive.name
        run('ditto', '-c', '-k', '--keepParent', app, package)
        signature = subprocess.check_output([sparkle / 'sign_update', package], text=True)
        output.mkdir()
        app.rename(output / app.name)
        package.rename(archive)
    print(output / app.name, archive, sep='\n')
    print(f"""<item>
  <title>MacDown+ {version}</title>
  <sparkle:minimumSystemVersion>{info['LSMinimumSystemVersion']}</sparkle:minimumSystemVersion>
  <enclosure url="https://github.com/HolgerZhang/macdown/releases/download/v{version}/{archive.name}"
             sparkle:version="{info['CFBundleVersion']}" sparkle:shortVersionString="{version}"
             {signature.strip()} type="application/octet-stream" />
</item>""")


if __name__ == '__main__':
    main()
