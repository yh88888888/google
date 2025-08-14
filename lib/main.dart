import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:http/http.dart' as http;

void main() {
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Google PKCE Login',
      theme: ThemeData(
        primarySwatch: Colors.blue,
      ),
      home: LoginPage(),
    );
  }
}

class LoginPage extends StatefulWidget {
  @override
  _LoginPageState createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  String _accessToken = '';
  String _idToken = '';
  bool _loading = false;

  String generateCodeVerifier([int length = 128]) {
    final rand = Random.secure();
    final code = List<int>.generate(length, (_) => rand.nextInt(256));
    return base64UrlEncode(code).replaceAll('=', '');
  }

  String generateCodeChallenge(String verifier) {
    final bytes = utf8.encode(verifier);
    final digest = sha256.convert(bytes);
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }

  Future<void> signInWithGoogle() async {
    setState(() {
      _loading = true;
    });

    final codeVerifier = generateCodeVerifier();
    final codeChallenge = generateCodeChallenge(codeVerifier);

    final clientId = '602229865227-h5sggk4mspald7nesdm4a9hdhkrct892.apps.googleusercontent.com';
    final redirectUri = 'com.googleusercontent.apps.602229865227-h5sggk4mspald7nesdm4a9hdhkrct892:/oauth2redirect';

    final authUrl = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'response_type': 'code',
      'client_id': clientId,
      'redirect_uri': redirectUri,
      'scope': 'openid email profile',
      'code_challenge': codeChallenge,
      'code_challenge_method': 'S256',
    });

    try {
      final result = await FlutterWebAuth2.authenticate(
        url: authUrl.toString(),
        callbackUrlScheme: 'com.googleusercontent.apps.602229865227-h5sggk4mspald7nesdm4a9hdhkrct892',
      );
      // 1) 리다이렉트 결과/코드가 실제로 왔는지 확인
      debugPrint('OAuth redirect result: $result');
      final uri = Uri.parse(result);
      final code = uri.queryParameters['code'];
      final error = uri.queryParameters['error'];
      if (error != null) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Auth error: $error')),
        );
        return;
      }
      if (code == null) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No "code" in redirect URL')),
        );
        return;
      }
      // 2) 백엔드로 코드 교환 요청
      final response = await http.post(
        Uri.parse('http://10.0.2.2:8080/token'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'code': code,
          'codeVerifier': codeVerifier,
          'redirectUri': redirectUri,
          'clientId': clientId,
        }),
      );
      debugPrint('Token exch status: ${response.statusCode}');
      debugPrint('Token exch body: ${response.body}');
      if (response.statusCode != 200) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Token exchange failed: ${response.statusCode}')),
        );
        return;
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      setState(() {
        _accessToken = (data['access_token'] ?? data['accessToken'] ?? '') as String;
        _idToken = (data['id_token'] ?? data['idToken'] ?? '') as String;
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
      debugPrint('Login error: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Login error: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Google PKCE Login')),
      body: Center(
        child: _loading
            ? CircularProgressIndicator()
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ElevatedButton(
                    onPressed: signInWithGoogle,
                    child: Text('Login with Google'),
                  ),
                  SizedBox(height: 20),
                  if (_accessToken.isNotEmpty) ...[
                    Text('Access Token:', style: TextStyle(fontWeight: FontWeight.bold)),
                    SizedBox(height: 5),
                    SelectableText(_accessToken),
                    SizedBox(height: 10),
                    Text('ID Token:', style: TextStyle(fontWeight: FontWeight.bold)),
                    SizedBox(height: 5),
                    SelectableText(_idToken),
                  ],
                ],
              ),
      ),
    );
  }
}
