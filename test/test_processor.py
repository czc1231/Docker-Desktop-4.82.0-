# -*- coding: utf-8 -*-
#
# 功能描述：验证 Docker Desktop ASAR 打包时保留官方 unpack 标记和旁挂文件。
# 版本：1.0.0

import subprocess

from lib.processor import DDProcessor


def test_get_unpack_pattern_uses_archive_header(tmp_path, monkeypatch):
    """原版旁挂目录中的额外文件不能被误标记为 unpack。"""
    archive = tmp_path / "original.asar"
    archive.touch()
    source_path = tmp_path / "app"
    unpacked_path = tmp_path / "app.asar.unpacked"
    source_path.mkdir()
    unpacked_path.mkdir()
    (source_path / "package.json").write_text('{"name":"desktop"}', encoding="utf-8")
    (unpacked_path / "package.json").write_text('{"type":"commonjs"}', encoding="utf-8")
    (unpacked_path / "native.node").write_bytes(b"official-native-module")

    def fake_run(*_args, **_kwargs):
        """模拟 asar 仅把原生模块登记为 unpack。"""
        return subprocess.CompletedProcess([], 0, "pack   : \\package.json\nunpack : \\native.node\n", "")

    monkeypatch.setattr(subprocess, "run", fake_run)

    pattern = DDProcessor.get_unpack_pattern(archive, source_path, "asar", unpacked_path)

    assert pattern == "app/native.node"
    assert (source_path / "native.node").read_bytes() == b"official-native-module"


def test_restore_unpacked_sidecars_only_adds_missing_files(tmp_path):
    """补回旁挂文件时不能覆盖打包器已经生成的 unpack 文件。"""
    original_path = tmp_path / "original"
    generated_path = tmp_path / "generated"
    original_path.mkdir()
    generated_path.mkdir()
    (original_path / "package.json").write_text('{"type":"commonjs"}', encoding="utf-8")
    (original_path / "native.node").write_bytes(b"official")
    (generated_path / "native.node").write_bytes(b"generated")

    DDProcessor.restore_unpacked_sidecars(original_path, generated_path)

    assert (generated_path / "package.json").read_text(encoding="utf-8") == '{"type":"commonjs"}'
    assert (generated_path / "native.node").read_bytes() == b"generated"
