// ApiServer — 本地 HTTP 服务，供外部工具（如 openclaw）读写灵感
//
// 端口: 38420（仅绑定 127.0.0.1，不对外网暴露）
//
// 接口：
//   GET  /health       探活
//   GET  /stats        返回灵感总数
//   POST /capture      写入一条灵感  {"content": "..."}
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

typedef InspirationSaver   = Future<int> Function(String content);
typedef InspirationCounter = int Function();

class ApiServer {
  static const port = 38420;

  HttpServer? _server;
  bool get isRunning => _server != null;

  Future<void> start({
    required InspirationSaver onCapture,
    required InspirationCounter onGetCount,
  }) async {
    if (_server != null) return;
    try {
      final address = Platform.isAndroid
          ? InternetAddress.anyIPv4
          : InternetAddress.loopbackIPv4;
      _server = await HttpServer.bind(address, port);
      debugPrint('[API] 🟢 Aurora Notes API: http://localhost:$port');
      _server!.listen(
        (req) => _handle(req, onCapture, onGetCount),
        onError: (e) => debugPrint('[API] Error: $e'),
      );
    } catch (e) {
      debugPrint('[API] 启动失败（端口 $port 可能被占用）: $e');
    }
  }

  void stop() {
    _server?.close(force: true);
    _server = null;
  }

  Future<void> _handle(
    HttpRequest req,
    InspirationSaver onCapture,
    InspirationCounter onGetCount,
  ) async {
    req.response.headers
      ..set('Content-Type', 'application/json; charset=utf-8')
      ..set('Access-Control-Allow-Origin', '*')
      ..set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS')
      ..set('Access-Control-Allow-Headers', 'Content-Type');

    if (req.method == 'OPTIONS') {
      req.response.statusCode = 200;
      await req.response.close();
      return;
    }

    // ── GET /health ──────────────────────────────────────────────────────────
    if (req.method == 'GET' && req.uri.path == '/health') {
      _respond(req, 200, {'status': 'ok', 'app': 'aurora-notes', 'port': port});
      return;
    }

    // ── GET /stats ───────────────────────────────────────────────────────────
    if (req.method == 'GET' && req.uri.path == '/stats') {
      _respond(req, 200, {'count': onGetCount(), 'status': 'ok'});
      return;
    }

    // ── POST /capture ────────────────────────────────────────────────────────
    if (req.method == 'POST' && req.uri.path == '/capture') {
      try {
        final raw  = await utf8.decoder.bind(req).join();
        final body = jsonDecode(raw) as Map<String, dynamic>;
        final content = (body['content'] as String? ?? '').trim();
        if (content.isEmpty) {
          _respond(req, 400, {'error': 'content is required'});
          return;
        }
        final id = await onCapture(content);
        _respond(req, 200, {'id': id, 'status': 'ok'});
      } catch (e) {
        _respond(req, 500, {'error': e.toString()});
      }
      return;
    }

    _respond(req, 404, {
      'error': 'Not found.',
      'endpoints': ['GET /health', 'GET /stats', 'POST /capture'],
    });
  }

  void _respond(HttpRequest req, int status, Map<String, dynamic> body) {
    req.response.statusCode = status;
    req.response.write(jsonEncode(body));
    req.response.close();
  }
}
