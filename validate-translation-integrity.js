// 功能描述：独立核对 Docker Desktop ASAR 头部哈希与前端程序内嵌哈希。
// 版本：1.1.0

const crypto = require("crypto");
const fs = require("fs");
const disk = require("asar/lib/disk");

/**
 * 计算 Electron 用于校验 ASAR 的头部哈希。
 * @param {string} asarPath ASAR 文件路径。
 * @returns {string} SHA-256 哈希。
 */
function calculateAsarHeaderHash(asarPath) {
  const header = disk.readArchiveHeaderSync(asarPath).header;
  return crypto.createHash("sha256").update(JSON.stringify(header)).digest("hex");
}

/**
 * 分块读取 Docker Desktop 前端程序中的 ASAR 完整性哈希。
 * @param {string} executablePath 前端程序路径。
 * @returns {string[]} 找到的全部内嵌哈希。
 */
function readEmbeddedHashes(executablePath) {
  const fileDescriptor = fs.openSync(executablePath, "r");
  const chunkSize = 4 * 1024 * 1024;
  const overlapSize = 512;
  const buffer = Buffer.alloc(chunkSize);
  const marker = Buffer.from(
    '"file":"resources\\\\app.asar","alg":"SHA256","value":"',
    "ascii",
  );
  const hashes = new Set();
  let tail = Buffer.alloc(0);
  let bytesRead = 0;
  let position = 0;

  try {
    do {
      bytesRead = fs.readSync(fileDescriptor, buffer, 0, chunkSize, position);
      const content = Buffer.concat([tail, buffer.subarray(0, bytesRead)]);
      let markerIndex = content.indexOf(marker);
      while (markerIndex !== -1) {
        const hashStart = markerIndex + marker.length;
        const hash = content.subarray(hashStart, hashStart + 64).toString("ascii");
        if (/^[0-9a-fA-F]{64}$/.test(hash)) {
          hashes.add(hash.toLowerCase());
        }
        markerIndex = content.indexOf(marker, hashStart + 64);
      }
      tail = Buffer.from(content.subarray(-overlapSize));
      position += bytesRead;
    } while (bytesRead > 0);
  } finally {
    fs.closeSync(fileDescriptor);
  }

  return [...hashes];
}

const [asarPath, executablePath] = process.argv.slice(2);
if (!asarPath || !executablePath) {
  throw new Error(
    "用法：node validate-translation-integrity.js <app.asar> <Docker Desktop.exe>",
  );
}

const asarHeaderHash = calculateAsarHeaderHash(asarPath);
const embeddedHashes = readEmbeddedHashes(executablePath);
const result = {
  asarHeaderHash,
  embeddedHashes,
  allMatch:
    embeddedHashes.length > 0 &&
    embeddedHashes.every((hash) => hash === asarHeaderHash),
};

console.log(JSON.stringify(result, null, 2));
process.exitCode = result.allMatch ? 0 : 1;
