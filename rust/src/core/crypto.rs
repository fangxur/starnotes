// ChaCha20-Poly1305 对称加密模块（使用纯 Rust 实现，避免 ring 的 native 初始化问题）
use anyhow::{anyhow, Result};
use chacha20poly1305::{
    aead::{Aead, KeyInit, OsRng},
    ChaCha20Poly1305, Key, Nonce,
};
use rand::RngCore;

/// 加密文本，返回 nonce(12B) || ciphertext+tag 格式的字节串
pub fn encrypt(plaintext: &[u8], key_bytes: &[u8]) -> Result<Vec<u8>> {
    if key_bytes.len() != 32 {
        return Err(anyhow!("key must be 32 bytes, got {}", key_bytes.len()));
    }
    let key = Key::from_slice(key_bytes);
    let cipher = ChaCha20Poly1305::new(key);

    let mut nonce_bytes = [0u8; 12];
    rand::thread_rng().fill_bytes(&mut nonce_bytes);
    let nonce = Nonce::from_slice(&nonce_bytes);

    let ciphertext = cipher
        .encrypt(nonce, plaintext)
        .map_err(|e| anyhow!("encrypt error: {}", e))?;

    let mut result = nonce_bytes.to_vec();
    result.extend_from_slice(&ciphertext);
    Ok(result)
}

/// 解密 nonce(12B) || ciphertext+tag 格式的字节串
pub fn decrypt(combined: &[u8], key_bytes: &[u8]) -> Result<Vec<u8>> {
    if combined.len() < 12 {
        return Err(anyhow!("data too short for decryption"));
    }
    if key_bytes.len() != 32 {
        return Err(anyhow!("key must be 32 bytes, got {}", key_bytes.len()));
    }
    let (nonce_bytes, ciphertext) = combined.split_at(12);
    let key = Key::from_slice(key_bytes);
    let cipher = ChaCha20Poly1305::new(key);
    let nonce = Nonce::from_slice(nonce_bytes);

    let plaintext = cipher
        .decrypt(nonce, ciphertext)
        .map_err(|e| anyhow!("decrypt error: {}", e))?;
    Ok(plaintext)
}

/// 生成 32 字节随机密钥
pub fn generate_key() -> Result<Vec<u8>> {
    let mut key = vec![0u8; 32];
    OsRng.fill_bytes(&mut key);
    Ok(key)
}
