// SQLite 数据库连接与 Schema 管理
use rusqlite::{Connection, Result as SqlResult, params};
use rand::RngCore;
use std::path::Path;

/// 初始化数据库，创建所需表
pub fn init_db(db_path: &str) -> SqlResult<Connection> {
    let conn = Connection::open(Path::new(db_path))?;

    // 开启 WAL 模式，提升并发写入性能
    conn.execute_batch("PRAGMA journal_mode=WAL;")?;

    conn.execute_batch(
        "CREATE TABLE IF NOT EXISTS inspirations (
            id               INTEGER PRIMARY KEY AUTOINCREMENT,
            content_encrypted BLOB NOT NULL,       -- ChaCha20 加密后的内容
            content_preview   TEXT,                -- 明文预览（前 30 字，用于 UI 显示）
            audio_path        TEXT,                -- 关联音频文件路径（可为空）
            timestamp         TEXT NOT NULL,       -- ISO 8601 时间戳
            created_at        INTEGER NOT NULL DEFAULT (strftime('%s','now')),
            updated_at        INTEGER NOT NULL DEFAULT (strftime('%s','now'))
        );

        CREATE TABLE IF NOT EXISTS echo_feedback (
            id                INTEGER PRIMARY KEY AUTOINCREMENT,
            source_id         INTEGER NOT NULL,    -- 当前录入的灵感 ID
            echo_id           INTEGER NOT NULL,    -- 被推荐的历史灵感 ID
            rating            INTEGER NOT NULL,    -- 1=好 -1=没道理
            created_at        INTEGER NOT NULL DEFAULT (strftime('%s','now')),
            FOREIGN KEY (source_id) REFERENCES inspirations(id),
            FOREIGN KEY (echo_id)   REFERENCES inspirations(id)
        );
        ",
    )?;
    Ok(conn)
}

/// 插入灵感记录，返回新记录 ID
pub fn insert_inspiration(
    conn: &Connection,
    encrypted_content: &[u8],
    preview: &str,
    audio_path: Option<&str>,
    timestamp: &str,
) -> SqlResult<i64> {
    conn.execute(
        "INSERT INTO inspirations (content_encrypted, content_preview, audio_path, timestamp)
         VALUES (?1, ?2, ?3, ?4)",
        params![encrypted_content, preview, audio_path, timestamp],
    )?;
    Ok(conn.last_insert_rowid())
}

/// 读取所有灵感记录（加密内容 + 元信息），按时间倒序
pub fn list_inspirations(conn: &Connection) -> SqlResult<Vec<(i64, Vec<u8>, String, Option<String>, String)>> {
    let mut stmt = conn.prepare(
        "SELECT id, content_encrypted, content_preview, audio_path, timestamp
         FROM inspirations ORDER BY created_at DESC",
    )?;
    let rows = stmt.query_map([], |row| {
        Ok((
            row.get::<_, i64>(0)?,
            row.get::<_, Vec<u8>>(1)?,
            // content_preview 建表时未加 NOT NULL，必须用 Option<String> 读取，否则 NULL 会 panic
            row.get::<_, Option<String>>(2)?.unwrap_or_default(),
            row.get::<_, Option<String>>(3)?,
            row.get::<_, String>(4)?,
        ))
    })?;
    rows.collect()
}

/// 按 ID 获取单条加密灵感
pub fn get_inspiration(conn: &Connection, id: i64) -> SqlResult<Option<(Vec<u8>, String, Option<String>, String)>> {
    let mut stmt = conn.prepare(
        "SELECT content_encrypted, content_preview, audio_path, timestamp
         FROM inspirations WHERE id = ?1",
    )?;
    let mut rows = stmt.query_map(params![id], |row| {
        Ok((
            row.get::<_, Vec<u8>>(0)?,
            // content_preview 允许 NULL，必须用 Option<String> 读取
            row.get::<_, Option<String>>(1)?.unwrap_or_default(),
            row.get::<_, Option<String>>(2)?,
            row.get::<_, String>(3)?,
        ))
    })?;
    if let Some(row) = rows.next() {
        Ok(Some(row?))
    } else {
        Ok(None)
    }
}

/// 物理删除灵感记录（同时删除相关反馈）
/// 为了安全，删除前使用随机数据覆写原有的加密内容和明文预览
pub fn delete_inspiration(conn: &Connection, id: i64) -> SqlResult<()> {
    // 1. 获取原数据长度（为了等长覆写）
    let mut stmt = conn.prepare("SELECT length(content_encrypted), length(content_preview) FROM inspirations WHERE id = ?1")?;
    let mut rows = stmt.query_map(params![id], |row| {
        Ok((row.get::<_, Option<usize>>(0)?, row.get::<_, Option<usize>>(1)?))
    })?;

    if let Some(Ok((enc_len, prev_len))) = rows.next() {
        // 2. 构造等长的随机无意义数据进行覆写
        let e_len = enc_len.unwrap_or(32);
        let p_len = prev_len.unwrap_or(10);
        
        let mut rand_enc = vec![0u8; e_len];
        rand::thread_rng().fill_bytes(&mut rand_enc);
        
        let mut rand_prev_bytes = vec![0u8; p_len];
        rand::thread_rng().fill_bytes(&mut rand_prev_bytes);
        let rand_prev = base64::Engine::encode(
            &base64::engine::general_purpose::STANDARD, 
            &rand_prev_bytes
        ).chars().take(p_len).collect::<String>();

        // 3. 执行覆写 (UPDATE)
        conn.execute(
            "UPDATE inspirations SET content_encrypted = ?1, content_preview = ?2 WHERE id = ?3",
            params![rand_enc, rand_prev, id],
        )?;
    }

    // 4. 执行真正的 DELETE
    conn.execute("DELETE FROM echo_feedback WHERE source_id = ?1 OR echo_id = ?1", params![id])?;
    conn.execute("DELETE FROM inspirations WHERE id = ?1", params![id])?;
    Ok(())
}

/// 记录用户对回声的反馈
pub fn save_echo_feedback(
    conn: &Connection,
    source_id: i64,
    echo_id: i64,
    rating: i32,
) -> SqlResult<()> {
    conn.execute(
        "INSERT INTO echo_feedback (source_id, echo_id, rating) VALUES (?1, ?2, ?3)",
        params![source_id, echo_id, rating],
    )?;
    Ok(())
}
