import { describe, expect, it } from '@ohos/hypium';
import { PairUriParser, ParsedPairUri } from '../../../../main/ets/core/auth/PairUriParser';

export default function pairUriParserTest(): void {
  describe('PairUriParserTest', () => {
    it('parses_standard_encoded_nuonuo_pair_uri', 0, () => {
      const uri: string = 'nuonuo://pair?server=https%3A%2F%2Fnuonuo.example.com%2Fv1%2F&code=k7qf2m9d';
      const parsed: ParsedPairUri | null = PairUriParser.parse(uri);
      expect(parsed !== null).assertTrue();
      if (parsed !== null) {
        expect(parsed.serverUrl).assertEqual('https://nuonuo.example.com');
        expect(parsed.code).assertEqual('K7QF-2M9D');
      }
    });

    it('normalizes_bare_lan_addresses_and_strips_v1_suffix', 0, () => {
      expect(PairUriParser.normalizeBaseUrl('192.168.1.18:7420/v1/')).assertEqual('http://192.168.1.18:7420');
      expect(PairUriParser.normalizeBaseUrl('HTTPS://Nuonuo.Local/v1')).assertEqual('https://Nuonuo.Local');
      expect(PairUriParser.isValidServerUrl('192.168.1.18:7420')).assertTrue();
      expect(PairUriParser.isValidServerUrl('http://bad host:7420')).assertFalse();
    });

    it('rejects_malformed_or_missing_parameter_uris', 0, () => {
      expect(PairUriParser.parse('https://example.com')).assertNull();
      expect(PairUriParser.parse('nuonuo://pair?server=http://192.168.1.2:7420')).assertNull();
      expect(PairUriParser.parse('nuonuo://pair?code=ABCD-1234')).assertNull();
      expect(PairUriParser.formatPairingCode('ab-cd 1234')).assertEqual('ABCD-1234');
    });
  });
}
