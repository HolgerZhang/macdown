"""命令行导出集成测试。Exercise the CLI in a built MacDown+ application."""

from pathlib import Path
import subprocess
import sys
import tempfile


def check(app):
    tool = Path(app).resolve() / 'Contents/SharedSupport/bin/macdown'
    with tempfile.TemporaryDirectory() as tmp:
        directory = Path(tmp)
        source = directory / '笔记 #1 %.md'
        source.write_text('# MacDown+\n\nHello **world**.\n', encoding='utf-8')

        def export(*args, success=True):
            result = subprocess.run([tool, '--export', *args], cwd=tmp, capture_output=True, timeout=30)
            if (result.returncode == 0) != success or result.returncode < 0:
                raise RuntimeError(args, result.returncode, result.stderr.decode(errors='replace'))

        for ext in ('html', 'pdf'):
            target = source.with_suffix('.' + ext)
            export(target.name, source.name)
            content = target.read_bytes()
            if ext == 'html':
                assert b'Hello <strong>world</strong>' in content
            else:
                assert content.startswith(b'%PDF-') and b'%%EOF' in content
            target.write_bytes(b'keep')
            export(target, source, success=False)
            assert target.read_bytes() == b'keep'
        export('out.html', 'absent.md', success=False)
        export('out.txt', source.name, success=False)
        export(success=False)
        source.write_bytes(b'\xff\xff')
        export('out.pdf', source.name, success=False)
        assert not list(directory.glob('out.*'))
        print('命令行导出测试通过。 CLI export checks passed.')


if __name__ == '__main__':
    check(sys.argv[1])
