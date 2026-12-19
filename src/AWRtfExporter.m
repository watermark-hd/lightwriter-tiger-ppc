// AWRtfExporter.m

#import "AWRtfExporter.h"
#import "AWOutlineParser.h"
#import "AWCommon.h"
#import "AWRuby.h"

// RTF の中に書けるように文字を置き換える。
// 英数字はそのまま、\ { } は前に \ をつけ、タブは \tab、それ以外（日本語など）は \u番号? にする。
// 速さのため、C の文字の並び（char の配列）に書いてから、最後に 1 回だけ足す
static void AWAppendRTFText(NSMutableString *rtf, NSString *text)
{
    unsigned int length = [text length];
    if (length == 0) {
        return;
    }
    unichar *chars = (unichar *)malloc(sizeof(unichar) * length);
    char *out = (char *)malloc(length * 9 + 1);   // 1 文字は長くても「\u-32768?」の 9 文字
    if (chars == NULL || out == NULL) {
        free(chars);
        free(out);
        return;
    }
    [text getCharacters:chars];
    char *p = out;
    unsigned int i;
    for (i = 0; i < length; i++) {
        unichar c = chars[i];
        if (c == '\\' || c == '{' || c == '}') {
            *p++ = '\\';
            *p++ = (char)c;
        } else if (c == '\t') {
            memcpy(p, "\\tab ", 5);
            p += 5;
        } else if (c >= 0x20 && c < 0x80) {
            *p++ = (char)c;
        } else if (c < 0x20) {
            // 制御文字は書かない
        } else {
            // RTF の \u は -32768〜32767 の数で書く決まり（大きい番号はマイナスにする）
            int n = (c > 32767) ? (int)c - 65536 : (int)c;
            p += sprintf(p, "\\u%d?", n);
        }
    }
    *p = '\0';
    [rtf appendString:[NSString stringWithCString:out encoding:NSASCIIStringEncoding]];
    free(chars);
    free(out);
}

// フォントの名前を RTF に書く形にする（日本語の名前は Shift_JIS の \'xx の並び）
static NSString *AWRTFFontName(NSString *name)
{
    NSData *data = [name dataUsingEncoding:NSShiftJISStringEncoding allowLossyConversion:YES];
    const unsigned char *bytes = [data bytes];
    NSMutableString *result = [NSMutableString string];
    unsigned int i;
    for (i = 0; i < [data length]; i++) {
        unsigned char b = bytes[i];
        if (b >= 0x20 && b < 0x80 && b != '\\' && b != '{' && b != '}' && b != ';') {
            [result appendFormat:@"%c", b];
        } else {
            [result appendFormat:@"\\'%02x", b];
        }
    }
    return result;
}

// 段落の切れはし（AWRuby の形）を書く。ルビつきの文字は、Word が昔から使っている「ルビのフィールド」にする：
//   {\field{\*\fldinst EQ \\* jc2 \\* "Font:明朝" \\* hps10 \\o\\ad(\\s\\up 9(かんじ),漢字)}{\fldrslt }}
// （\\ はフィールドの中の \ 。jc2 はルビを均等に、hps はルビの大きさ、up は持ち上げる高さ）
static void AWAppendRTFSegments(NSMutableString *rtf, NSArray *segments, NSString *fontName, int size)
{
    unsigned int i;
    for (i = 0; i < [segments count]; i++) {
        NSDictionary *segment = [segments objectAtIndex:i];
        NSString *text = [segment objectForKey:AW_RUBY_TEXT];
        NSString *ruby = [segment objectForKey:AW_RUBY_RUBY];
        if (ruby == nil) {
            AWAppendRTFText(rtf, text);
            continue;
        }
        int rubySize = MAX(6, size / 2);              // 半ポイント
        int raise = (int)(size * 0.43f + 0.5f);       // ポイント（10.5pt の本文で 9）
        [rtf appendFormat:@"{\\field{\\*\\fldinst {EQ \\\\* jc2 \\\\* \"Font:"];
        AWAppendRTFText(rtf, fontName);
        [rtf appendFormat:@"\" \\\\* hps%d \\\\o\\\\ad(\\\\s\\\\up %d(", rubySize, raise];
        AWAppendRTFText(rtf, ruby);
        [rtf appendString:@"),"];
        AWAppendRTFText(rtf, text);
        // 表示用の結果（fldrslt）は空にする。Word 2004 は開くときに作り直すので困らず、
        // LibreOffice は中身があると親文字を 2 回表示してしまうため（2026-12-04 に両方で確認）
        [rtf appendString:@")}}{\\fldrslt }}"];
    }
}

@implementation AWRtfExporter

+ (BOOL)exportText:(NSString *)text
            toPath:(NSString *)path
            layout:(AWExportLayout)layout
              font:(AWExportFont)font
   includeHeadings:(BOOL)includeHeadings
      keepHeadings:(NSIndexSet *)keepHeadings
      chapterBreak:(BOOL)chapterBreak
         fullWidth:(BOOL)fullWidth
              ruby:(BOOL)ruby
             error:(NSString **)message
{
    NSString *bodyFont = [AWDocxExporter bodyFontNameFor:font];
    NSTimeInterval start = AWNow();
    AWPageSetup s = [AWDocxExporter pageSetupForLayout:layout];
    BOOL toFullWidth = fullWidth && s.vertical;
    int base = s.fontSize;
    int sizes[3] = { base + 7, base + 3, base };

    NSMutableString *rtf = [NSMutableString stringWithCapacity:[text length] * 7 + 2000];
    // 頭：文字コードは日本語（932）、フォントの一覧
    [rtf appendFormat:@"{\\rtf1\\ansi\\ansicpg932\\deff0\\uc1\n"
        "{\\fonttbl{\\f0\\fnil\\fcharset128 %@;}{\\f1\\fnil\\fcharset128 %@;}}\n",
        AWRTFFontName([AWDocxExporter bodyFontNameFor:font]),
        AWRTFFontName([AWDocxExporter headingFontNameFor:font])];
    // 書式の一覧（本文と見出し 1〜3。見出しは Word の見出しの一覧に出るよう outlinelevel をつける）
    [rtf appendFormat:@"{\\stylesheet{\\s0\\f0\\fs%d\\sl%d\\slmult0 Normal;}", base, s.linePitch];
    int i;
    for (i = 0; i < 3; i++) {
        [rtf appendFormat:@"{\\s%d\\sbasedon0\\snext0\\keepn\\outlinelevel%d\\sb%d\\sa120\\f1\\fs%d\\b heading %d;}",
            i + 1, i, (i == 0) ? 240 : 120, sizes[i], i + 1];
    }
    [rtf appendString:@"}\n"];
    // 用紙・余白・縦書き・ページ番号
    [rtf appendFormat:@"\\paperw%d\\paperh%d\\margl%d\\margr%d\\margt%d\\margb%d\n"
        "\\sectd\\pgwsxn%d\\pghsxn%d\\marglsxn%d\\margrsxn%d\\margtsxn%d\\margbsxn%d%@\n"
        "{\\footer\\pard\\qc\\plain\\f0\\fs%d{\\field{\\*\\fldinst PAGE}{\\fldrslt 1}}\\par}\n",
        s.pageWidth, s.pageHeight, s.marginLeft, s.marginRight, s.marginTop, s.marginBottom,
        s.pageWidth, s.pageHeight, s.marginLeft, s.marginRight, s.marginTop, s.marginBottom,
        s.vertical ? @"\\stextflow1" : @"", base];

    // 段落を 1 行ずつ
    unsigned int length = [text length];
    NSUInteger lineStart = 0, lineEnd = 0, contentsEnd = 0;
    BOOL anything = NO;
    BOOL breakPending = NO;
    while (lineEnd < length) {
        [text getLineStart:&lineStart end:&lineEnd contentsEnd:&contentsEnd forRange:NSMakeRange(lineEnd, 0)];
        unsigned int titleStart = 0;
        int level = [AWOutlineParser headingLevelInString:text lineStart:lineStart
                                              contentsEnd:contentsEnd titleStart:&titleStart];
        NSString *line = nil;
        if (level > 0) {
            BOOL pageBreak = chapterBreak && level == 1 && anything;
            NSString *title = [text substringWithRange:NSMakeRange(titleStart, contentsEnd - titleStart)];
            if (!includeHeadings) {
                breakPending = breakPending || pageBreak;   // 見出しは書かないが、章の区切りは残す
                if (![keepHeadings containsIndex:lineStart]) {
                    continue;
                }
                line = title;   // 短い名前を付けた行は、記号を外して本文として書く
            } else {
                [rtf appendFormat:@"\\pard\\plain\\s%d\\keepn\\outlinelevel%d\\sb%d\\sa120%@\\f1\\fs%d\\b ",
                    level, level - 1, (level == 1) ? 240 : 120,
                    (pageBreak || breakPending) ? @"\\pagebb" : @"", sizes[level - 1]];
                AWAppendRTFSegments(rtf, [AWDocxExporter segmentsForLine:title ruby:ruby fullWidth:toFullWidth],
                                    bodyFont, sizes[level - 1]);
                [rtf appendString:@"\\par\n"];
                breakPending = NO;
                anything = YES;
                continue;
            }
        }
        if (line == nil) {
            line = [text substringWithRange:NSMakeRange(lineStart, contentsEnd - lineStart)];
        }
        if (!anything && [line length] == 0) {
            continue;   // 先頭の空行は書かない
        }
        // \sl（行の送り）は「少なくともこの間隔」。字が大きめでも端が切れないように
        [rtf appendFormat:@"\\pard\\plain\\s0\\qj\\sl%d\\slmult0%@\\f0\\fs%d ",
            s.linePitch, breakPending ? @"\\pagebb" : @"", base];
        AWAppendRTFSegments(rtf, [AWDocxExporter segmentsForLine:line ruby:ruby fullWidth:toFullWidth], bodyFont, base);
        [rtf appendString:@"\\par\n"];
        breakPending = NO;
        anything = YES;
    }
    [rtf appendString:@"}\n"];

    // 中身はすべて英数字なので ASCII で書ける
    NSData *data = [rtf dataUsingEncoding:NSASCIIStringEncoding allowLossyConversion:YES];
    BOOL ok = [data writeToFile:path atomically:YES];
    if (!ok && message != NULL) {
        *message = AWStr("書き出したファイルを、選んだ場所に置けませんでした。");
    }
    NSLog(@"[AW] export rtf: %.3f sec (%@)", AWNow() - start, [path lastPathComponent]);
    return ok;
}

@end
