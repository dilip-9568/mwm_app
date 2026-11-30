import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart';

void main() {
  test(r'parseBatch splits a Service Layer $batch reply', () {
    // Captured from SAP B1 10.0 FP 2111: a $count that succeeded and one
    // with a bad filter.
    const boundary = 'batchresponse_PKl7C6jW';
    const reply = '\r\n--$boundary\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n\r\n'
        'HTTP/1.1 200 OK\r\nContent-Type: text/plain;charset=utf-8\r\nContent-Length: 2\r\nDataServiceVersion: 3.0\r\n\r\n'
        '12\r\n\r\n'
        '--$boundary\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n\r\n'
        'HTTP/1.1 400 Bad Request\r\nContent-Type: application/json;charset=utf-8\r\nContent-Length: 166\r\n'
        'DataServiceVersion: 3.0\r\n\r\n'
        '{\n   "error" : {\n      "code" : 201,\n      "message" : {\n         "lang" : "en-us",\n'
        '         "value" : "Query string error - Invalid filter condition"\n      }\n   }\n}\n\r\n'
        '--$boundary--\r\n';

    final parts = ServiceLayerClient.parseBatch(reply, boundary);

    expect(parts, hasLength(2));
    expect(parts[0].status, 200);
    expect(parts[0].body, '12');
    expect(parts[1].status, 400);
    expect(parts[1].body, contains('Invalid filter condition'));
  });

  test('parseBatch without a boundary returns nothing', () {
    expect(ServiceLayerClient.parseBatch('anything', ''), isEmpty);
  });
}
