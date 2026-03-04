// 基于 TF-IDF 词频的简化向量检索模块
// 注：MVP 阶段使用轻量级词频向量代替重型 Embedding 模型，保证离线首启即可用
use rusqlite::{Connection, Result as SqlResult, params};
use std::collections::HashMap;

/// 初始化向量存储表
pub fn init_vector_table(conn: &Connection) -> SqlResult<()> {
    conn.execute_batch(
        "CREATE TABLE IF NOT EXISTS inspiration_vectors (
            inspiration_id  INTEGER PRIMARY KEY,
            vector_json     TEXT NOT NULL,
            content_tokens  TEXT NOT NULL,
            FOREIGN KEY (inspiration_id) REFERENCES inspirations(id)
        );"
    )?;
    Ok(())
}

/// 判断字符是否是中文
fn is_cjk(c: char) -> bool {
    ('\u{4e00}'..='\u{9fff}').contains(&c)
}

/// 对文本进行简单分词（中英文混合）
fn tokenize(text: &str) -> Vec<String> {
    let text = text.to_lowercase();

    // 英文/数字词元（按非字母数字边界切割）
    let mut tokens: Vec<String> = text
        .split(|c: char| !c.is_alphanumeric())
        .filter(|s: &&str| !s.is_empty() && s.len() > 1 && !s.chars().all(|c| is_cjk(c)))
        .map(|s| s.to_string())
        .collect();

    // 中文字符提取（单字 + 双字 n-gram）
    let chars: Vec<char> = text.chars().filter(|c| is_cjk(*c)).collect();
    for i in 0..chars.len() {
        tokens.push(chars[i].to_string());
        if i + 1 < chars.len() {
            tokens.push(format!("{}{}", chars[i], chars[i + 1]));
        }
    }
    tokens
}

/// 计算词频向量 (TF)
fn build_tf_vector(tokens: &[String]) -> HashMap<String, f32> {
    let total = tokens.len() as f32;
    if total == 0.0 {
        return HashMap::new();
    }
    let mut freq: HashMap<String, f32> = HashMap::new();
    for token in tokens {
        *freq.entry(token.clone()).or_insert(0.0) += 1.0;
    }
    for v in freq.values_mut() {
        *v /= total;
    }
    freq
}

/// 余弦相似度
fn cosine_similarity(a: &HashMap<String, f32>, b: &HashMap<String, f32>) -> f32 {
    let mut dot = 0.0f32;
    let mut norm_a = 0.0f32;
    let mut norm_b = 0.0f32;
    for (k, va) in a {
        norm_a += va * va;
        if let Some(vb) = b.get(k) {
            dot += va * vb;
        }
    }
    for vb in b.values() {
        norm_b += vb * vb;
    }
    if norm_a == 0.0 || norm_b == 0.0 {
        0.0
    } else {
        dot / (norm_a.sqrt() * norm_b.sqrt())
    }
}

/// 索引新灵感的向量
pub fn index_inspiration(conn: &Connection, inspiration_id: i64, content: &str) -> SqlResult<()> {
    let tokens = tokenize(content);
    let vec = build_tf_vector(&tokens);
    let vector_json = serde_json::to_string(&vec).unwrap_or_default();
    let tokens_str = tokens.join(" ");

    conn.execute(
        "INSERT OR REPLACE INTO inspiration_vectors (inspiration_id, vector_json, content_tokens)
         VALUES (?1, ?2, ?3)",
        params![inspiration_id, vector_json, tokens_str],
    )?;
    Ok(())
}

/// 检索与查询文本最相似的 top-k 条历史灵感 ID（排除自身）
pub fn search_similar(
    conn: &Connection,
    query: &str,
    exclude_id: Option<i64>,
    top_k: usize,
) -> SqlResult<Vec<(i64, f32)>> {
    let query_tokens = tokenize(query);
    if query_tokens.is_empty() {
        return Ok(vec![]);
    }
    let query_vec = build_tf_vector(&query_tokens);

    let mut stmt = conn.prepare(
        "SELECT inspiration_id, vector_json FROM inspiration_vectors",
    )?;
    let rows = stmt.query_map([], |row| {
        Ok((row.get::<_, i64>(0)?, row.get::<_, String>(1)?))
    })?;

    let mut scores: Vec<(i64, f32)> = Vec::new();
    for row in rows {
        let (id, json) = row?;
        if let Some(excl) = exclude_id {
            if id == excl {
                continue;
            }
        }
        if let Ok(vec) = serde_json::from_str::<HashMap<String, f32>>(&json) {
            let score = cosine_similarity(&query_vec, &vec);
            if score > 0.1 {
                scores.push((id, score));
            }
        }
    }

    scores.sort_by(|a, b| b.1.partial_cmp(&a.1).unwrap_or(std::cmp::Ordering::Equal));
    scores.truncate(top_k);
    Ok(scores)
}
