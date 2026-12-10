import { describe, expect, it } from '@ohos/hypium';
import { FormatUtil } from '../../../main/ets/shared/utils/FormatUtil';

function hasLoneSurrogate(text: string): boolean {
  for (let i: number = 0; i < text.length; i++) {
    const code: number = text.charCodeAt(i);
    if (code >= 0xD800 && code <= 0xDBFF) {
      if (i + 1 >= text.length) {
        return true;
      }
      const next: number = text.charCodeAt(i + 1);
      if (next < 0xDC00 || next > 0xDFFF) {
        return true;
      }
      i++;
    } else if (code >= 0xDC00 && code <= 0xDFFF) {
      return true;
    }
  }
  return false;
}

export default function formatUtilTest(): void {
  describe('FormatUtilTest', () => {
    it('returns_short_and_exact_length_filenames_unchanged', 0, () => {
      expect(FormatUtil.middleTruncate('')).assertEqual('');
      expect(FormatUtil.middleTruncate('notes.md')).assertEqual('notes.md');
      expect(FormatUtil.middleTruncate('notes.md', 20)).assertEqual('notes.md');

      const exact24: string = 'report-2026.final.v2.pdf';
      expect(Array.from(exact24).length).assertEqual(24);
      expect(FormatUtil.middleTruncate(exact24)).assertEqual(exact24);

      const emojiExact: string = '🎉报告𠀀.pdf';
      expect(Array.from(emojiExact).length).assertEqual(8);
      expect(FormatUtil.middleTruncate(emojiExact, 8)).assertEqual(emojiExact);
    });

    it('preserves_stem_and_extension_for_long_xlsx_and_pdf_files', 0, () => {
      const xlsxName: string = '2026-Q4-quarterly-finance-report-v3.xlsx';
      const truncatedXlsx: string = FormatUtil.middleTruncate(xlsxName, 20);
      expect(truncatedXlsx).assertEqual('2026-Q4-qua\u2026-v3.xlsx');
      expect(Array.from(truncatedXlsx).length).assertEqual(20);
      expect(truncatedXlsx.endsWith('-v3.xlsx')).assertTrue();

      const pdfName: string = 'product-design-review-handover-notes-final.pdf';
      const truncatedPdf: string = FormatUtil.middleTruncate(pdfName);
      expect(truncatedPdf).assertEqual('product-design-r\u2026nal.pdf');
      expect(Array.from(truncatedPdf).length).assertEqual(24);
      expect(truncatedPdf.endsWith('.pdf')).assertTrue();

      const fileCardName: string = 'project-architecture-proposal-2026-v3.xlsx';
      const truncatedCard: string = FormatUtil.middleTruncate(fileCardName, 26);
      expect(truncatedCard).assertEqual('project-architect\u2026-v3.xlsx');
      expect(Array.from(truncatedCard).length).assertEqual(26);
    });

    it('preserves_multi_dot_version_numbers_and_compound_extensions', 0, () => {
      const versionedShort: string = 'report-2026.final.v2.pdf';
      const truncatedShort: string = FormatUtil.middleTruncate(versionedShort, 18);
      expect(truncatedShort).assertEqual('report-202\u2026.v2.pdf');
      expect(Array.from(truncatedShort).length).assertEqual(18);
      expect(truncatedShort.endsWith('.v2.pdf')).assertTrue();

      const versionedLong: string = 'quarterly-financial-report-2026.final.v2.pdf';
      const truncatedLong: string = FormatUtil.middleTruncate(versionedLong, 24);
      expect(truncatedLong).assertEqual('quarterly-financ\u2026.v2.pdf');
      expect(Array.from(truncatedLong).length).assertEqual(24);
      expect(truncatedLong.endsWith('.v2.pdf')).assertTrue();

      const tarGzName: string = 'nuonuo-harmony-backup-20261210.tar.gz';
      const truncatedTarGz: string = FormatUtil.middleTruncate(tarGzName, 22);
      expect(truncatedTarGz).assertEqual('nuonuo-harmony\u2026.tar.gz');
      expect(Array.from(truncatedTarGz).length).assertEqual(22);
      expect(truncatedTarGz.endsWith('.tar.gz')).assertTrue();
    });

    it('keeps_cjk_rare_ideographs_and_emoji_surrogate_pairs_intact', 0, () => {
      const cjkAndEmoji: string = '🎉2026年度𠀀产品规划与财务汇总报告最终版_v3.xlsx';
      const truncatedCjk: string = FormatUtil.middleTruncate(cjkAndEmoji, 20);
      expect(truncatedCjk).assertEqual('🎉2026年度𠀀产品规\u2026_v3.xlsx');
      expect(Array.from(truncatedCjk).length).assertEqual(20);
      expect(hasLoneSurrogate(truncatedCjk)).assertFalse();

      // Boundary cut directly after a 2-code-unit emoji surrogate pair
      const boundaryEmoji: string = 'abcdefghij🚀klmnopqrstuvwxyz.pdf';
      const truncatedBoundary: string = FormatUtil.middleTruncate(boundaryEmoji, 19);
      expect(truncatedBoundary).assertEqual('abcdefghij🚀\u2026xyz.pdf');
      expect(Array.from(truncatedBoundary).length).assertEqual(19);
      expect(hasLoneSurrogate(truncatedBoundary)).assertFalse();

      // Rare CJK Extension B ideograph near the tail boundary
      const tailRareCjk: string = '超长归档文件名称前缀示例文档内容𠀀𠀁𠀂.pdf';
      const truncatedTailRare: string = FormatUtil.middleTruncate(tailRareCjk, 16);
      expect(Array.from(truncatedTailRare).length).assertEqual(16);
      expect(truncatedTailRare.endsWith('𠀀𠀁𠀂.pdf')).assertTrue();
      expect(hasLoneSurrogate(truncatedTailRare)).assertFalse();
    });

    it('middle_truncates_extensionless_hashes_dotfiles_and_small_limits', 0, () => {
      const sha256Hex: string = '9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08';
      const truncatedHash: string = FormatUtil.middleTruncate(sha256Hex, 20);
      expect(truncatedHash).assertEqual('9f86d081884c7\u2026f00a08');
      expect(Array.from(truncatedHash).length).assertEqual(20);

      const dotfile: string = '.very-long-hidden-configuration-file';
      const truncatedDotfile: string = FormatUtil.middleTruncate(dotfile, 16);
      expect(Array.from(truncatedDotfile).length).assertEqual(16);
      expect(truncatedDotfile.indexOf('\u2026') >= 0).assertTrue();
      expect(truncatedDotfile.startsWith('.very-long')).assertTrue();

      const overlongSuffix: string = 'archive.superlongsuffixname';
      const truncatedOverlong: string = FormatUtil.middleTruncate(overlongSuffix, 16);
      expect(Array.from(truncatedOverlong).length).assertEqual(16);
      expect(truncatedOverlong.indexOf('\u2026') >= 0).assertTrue();

      expect(FormatUtil.middleTruncate('abcdefghij', 6)).assertEqual('abcde\u2026');
      expect(FormatUtil.middleTruncate('abcde', 6)).assertEqual('abcde');
      expect(FormatUtil.middleTruncate('abcdefghij', 1)).assertEqual('a\u2026');

      const smallEmoji: string = '🚀🎉你好世界测试';
      const truncatedSmallEmoji: string = FormatUtil.middleTruncate(smallEmoji, 4);
      expect(truncatedSmallEmoji).assertEqual('🚀🎉你\u2026');
      expect(hasLoneSurrogate(truncatedSmallEmoji)).assertFalse();
    });
  });
}
