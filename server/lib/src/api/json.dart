import 'dart:convert';

import 'package:shelf/shelf.dart';

const jsonHeaders = {'Content-Type': 'application/json; charset=utf-8'};

Response jsonResponse(Object? body, {int status = 200}) =>
    Response(status, body: jsonEncode(body), headers: jsonHeaders);
