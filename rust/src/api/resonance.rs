// FFI 接口：暴露给 Flutter 侧的所有公开 API
// 所有函数均不能 panic！错误必须通过 anyhow::Error 返回。
//
// 设计说明：
//   - 使用全局 Mutex<Option<String>> 仅存储 db_path
//   - 每个 API 调用按需打开 Connection，避免跨线程传递 Connection 引发的 Send 问题
use crate::core::{crypto, db, vector};
use base64::{Engine as _, engine::general_purpose::STANDARD as BASE64};
use chrono::Utc;
use std::sync::Mutex;

static DB_PATH: Mutex<Option<String>> = Mutex::new(None);

fn open_conn() -> Result<rusqlite::Connection, anyhow::Error> {
    let guard = DB_PATH
        .lock()
        .map_err(|e| anyhow::anyhow!("DB_PATH mutex poisoned: {}", e))?;
    let path = guard
        .as_ref()
        .ok_or_else(|| anyhow::anyhow!("DB not initialized. Call init_database first."))?;
    Ok(db::init_db(path)?)
}

/// Flutter 数据模型：单条灵感记录
#[derive(Debug)]
pub struct Inspiration {
    pub id: i64,
    pub content: String,
    pub preview: String,
    pub audio_path: String,
    pub timestamp: String,
}

/// 初始化数据库（建立连接、建表），Flutter 启动时调用一次
pub fn init_database(db_path: String) -> Result<(), anyhow::Error> {
    {
        let mut guard = DB_PATH
            .lock()
            .map_err(|e| anyhow::anyhow!("DB_PATH mutex poisoned on init: {}", e))?;
        *guard = Some(db_path.clone());
    }
    let conn = db::init_db(&db_path)
        .map_err(|e| anyhow::anyhow!("init_db failed: {}", e))?;
    vector::init_vector_table(&conn)
        .map_err(|e| anyhow::anyhow!("init_vector_table failed: {}", e))?;
    Ok(())
}

/// 保存文字灵感（加密存储 + 向量索引），返回新记录 ID
pub fn save_inspiration(content: String, key_b64: String) -> Result<i64, anyhow::Error> {
    let key = BASE64.decode(&key_b64)?;
    let encrypted = crypto::encrypt(content.as_bytes(), &key)?;
    let preview: String = content.chars().take(30).collect();
    let timestamp = Utc::now().to_rfc3339();

    let conn = open_conn()?;
    let id = db::insert_inspiration(&conn, &encrypted, &preview, None, &timestamp)?;
    let _ = vector::index_inspiration(&conn, id, &content);
    Ok(id)
}

/// 保存文字灵感（指定时间戳，用于模拟数据注入）
pub fn save_inspiration_at(content: String, key_b64: String, timestamp: String) -> Result<i64, anyhow::Error> {
    let key = BASE64.decode(&key_b64)?;
    let encrypted = crypto::encrypt(content.as_bytes(), &key)?;
    let preview: String = content.chars().take(30).collect();

    let conn = open_conn()?;
    let id = db::insert_inspiration(&conn, &encrypted, &preview, None, &timestamp)?;
    let _ = vector::index_inspiration(&conn, id, &content);
    Ok(id)
}

/// 保存语音灵感（带音频文件路径）
pub fn save_voice_inspiration(
    content: String,
    audio_path: String,
    key_b64: String,
) -> Result<i64, anyhow::Error> {
    let key = BASE64.decode(&key_b64)?;
    let encrypted = crypto::encrypt(content.as_bytes(), &key)?;
    let preview: String = content.chars().take(30).collect();
    let timestamp = Utc::now().to_rfc3339();

    let conn = open_conn()?;
    let audio: Option<&str> = if audio_path.is_empty() { None } else { Some(&audio_path) };
    let id = db::insert_inspiration(&conn, &encrypted, &preview, audio, &timestamp)?;
    let _ = vector::index_inspiration(&conn, id, &content);
    Ok(id)
}

/// 加载所有灵感（解密后返回）
pub fn load_inspirations(key_b64: String) -> Result<Vec<Inspiration>, anyhow::Error> {
    let key = BASE64.decode(&key_b64)?;
    let conn = open_conn()?;
    let rows = db::list_inspirations(&conn)?;

    let mut result = Vec::new();
    for (id, encrypted, preview, audio_path, timestamp) in rows {
        let content = match crypto::decrypt(&encrypted, &key) {
            Ok(plain) => String::from_utf8_lossy(&plain).to_string(),
            Err(_) => "[解密失败]".to_string(),
        };
        result.push(Inspiration {
            id,
            content,
            preview,
            audio_path: audio_path.unwrap_or_default(),
            timestamp,
        });
    }
    Ok(result)
}

/// 获取单条灵感详情（解密）
pub fn get_inspiration_by_id(id: i64, key_b64: String) -> Result<Inspiration, anyhow::Error> {
    let key = BASE64.decode(&key_b64)?;
    let conn = open_conn()?;

    let row = db::get_inspiration(&conn, id)?
        .ok_or_else(|| anyhow::anyhow!("inspiration not found: {}", id))?;
    let (encrypted, preview, audio_path, timestamp) = row;
    let plain = crypto::decrypt(&encrypted, &key)?;
    let content = String::from_utf8_lossy(&plain).to_string();

    Ok(Inspiration {
        id,
        content,
        preview,
        audio_path: audio_path.unwrap_or_default(),
        timestamp,
    })
}

/// 删除灵感（物理删除 + 向量索引清除）
pub fn delete_inspiration(id: i64) -> Result<(), anyhow::Error> {
    let conn = open_conn()?;
    // 先删向量索引（它有外键引用 inspirations 表）
    conn.execute(
        "DELETE FROM inspiration_vectors WHERE inspiration_id = ?1",
        rusqlite::params![id],
    )?;
    // 再删回声反馈和灵感主记录
    db::delete_inspiration(&conn, id)?;
    Ok(())
}

/// 搜索命中结果（ID + 相似度分数）
#[derive(Debug)]
pub struct SearchHit {
    pub id: i64,
    pub score: f64,
}

/// 通用语义搜索：根据查询文本检索相似灵感，返回 ID + 分数列表
pub fn search_inspirations(query: String, top_k: i32) -> Result<Vec<SearchHit>, anyhow::Error> {
    let conn = open_conn()?;
    let results = vector::search_similar(&conn, &query, None, top_k as usize)?;
    Ok(results
        .into_iter()
        .map(|(id, score)| SearchHit {
            id,
            score: score as f64,
        })
        .collect())
}

/// 检索语义相关的历史灵感（回声推荐），返回相似灵感 ID 列表
pub fn search_echo(query: String, exclude_id: i64) -> Result<Vec<i64>, anyhow::Error> {
    let conn = open_conn()?;
    let results = vector::search_similar(&conn, &query, Some(exclude_id), 5)?;
    Ok(results.into_iter().map(|(id, _)| id).collect())
}

/// 记录用户对回声的评价（1=有用 / -1=没道理）
pub fn rate_echo(source_id: i64, echo_id: i64, is_helpful: bool) -> Result<(), anyhow::Error> {
    let conn = open_conn()?;
    db::save_echo_feedback(
        &conn,
        source_id,
        echo_id,
        if is_helpful { 1 } else { -1 },
    )?;
    Ok(())
}

/// 生成 32 字节随机加密密钥（Base64 编码返回），首次安装时调用
pub fn generate_encryption_key() -> Result<String, anyhow::Error> {
    let key = crypto::generate_key()?;
    Ok(BASE64.encode(&key))
}
