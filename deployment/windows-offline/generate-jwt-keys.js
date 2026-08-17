'use strict';

const { generateKeyPairSync } = require('node:crypto');
const { writeFileSync } = require('node:fs');
const { resolve } = require('node:path');

const { privateKey, publicKey } = generateKeyPairSync('rsa', {
  modulusLength: 2048,
  publicKeyEncoding: {
    type: 'spki',
    format: 'pem',
  },
  privateKeyEncoding: {
    type: 'pkcs8',
    format: 'pem',
  },
});

function toEnvValue(pem) {
  return pem.replaceAll('\r\n', '\n').replaceAll('\n', '\\n').trim();
}

const output = {
  JWT_PRIVATE_KEY: toEnvValue(privateKey),
  JWT_PUBLIC_KEY: toEnvValue(publicKey),
};

const outFile = resolve(process.argv[2] || 'jwt-keys.json');
writeFileSync(outFile, `${JSON.stringify(output, null, 2)}\n`, 'utf8');
console.log(outFile);
