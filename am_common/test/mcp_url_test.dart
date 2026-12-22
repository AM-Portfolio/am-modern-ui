import 'package:am_common/core/config/env_domains.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('each environment has its own MCP server', () {
    expect(EnvDomains.mcpUrlFor('am.asrax.in'), 'https://mcp.asrax.in/mcp');
    expect(EnvDomains.mcpUrlFor('am-dev.asrax.in'), 'https://mcp-dev.asrax.in/mcp');
    expect(EnvDomains.mcpUrlFor('am-preprod.asrax.in'), 'https://mcp-preprod.asrax.in/mcp');
  });

  test('a host with no known MCP server gives none, not a guess', () {
    expect(EnvDomains.mcpUrlFor(''), isNull);
    expect(EnvDomains.mcpUrlFor('localhost:9000'), isNull);
    expect(EnvDomains.mcpUrlFor('amazing.example.com'), isNull);
  });
}
