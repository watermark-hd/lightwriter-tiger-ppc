// AWDocxExporter.m

#import "AWDocxExporter.h"
#import "AWOutlineParser.h"
#import "AWRuby.h"
#import "AWCommon.h"
#import <objc/objc-runtime.h>

static AWPageSetup AWSetupForLayout(AWExportLayout layout)
{
    AWPageSetup s;
    switch (layout) {
    case AWLayoutBunko:
        // 文庫本（A6：105×148 mm）。9 pt、1 ページ 17 行 × 37 字ほど
        s.pageWidth = 5953; s.pageHeight = 8391;
        s.marginTop = 851; s.marginBottom = 794; s.marginLeft = 680; s.marginRight = 680;
        s.fontSize = 18; s.linePitch = 270; s.vertical = YES;
        break;
    case AWLayoutA4Horizontal:
        s.pageWidth = 11906; s.pageHeight = 16838;
        s.marginTop = 1985; s.marginBottom = 1701; s.marginLeft = 1701; s.marginRight = 1701;
        s.fontSize = 21; s.linePitch = 360; s.vertical = NO;
        break;
    default:
        // A4（210×297 mm）縦置きに縦書き。10.5 pt
        s.pageWidth = 11906; s.pageHeight = 16838;
        s.marginTop = 1701; s.marginBottom = 1701; s.marginLeft = 1701; s.marginRight = 1701;
        s.fontSize = 21; s.linePitch = 360; s.vertical = YES;
        break;
    }
    return s;
}

// XML の中に書けるように、特別な文字を置き換える（& < > " と、XML に書けない制御文字）。
// 速さのため、ふつうの文字が続くところはまとめてコピーする
static NSString *AWEscapeXML(NSString *text)
{
    unsigned int length = [text length];
    NSMutableString *result = nil;
    unsigned int runStart = 0;
    unsigned int i;
    for (i = 0; i < length; i++) {
        unichar c = [text characterAtIndex:i];
        NSString *replacement = nil;
        if (c == '&') {
            replacement = @"&amp;";
        } else if (c == '<') {
            replacement = @"&lt;";
        } else if (c == '>') {
            replacement = @"&gt;";
        } else if (c == '"') {
            replacement = @"&quot;";
        } else if ((c < 0x20 && c != '\t') || c == 0xFFFE || c == 0xFFFF) {
            replacement = @"";   // XML に書けない文字は捨てる
        } else {
            continue;
        }
        if (result == nil) {
            result = [NSMutableString stringWithCapacity:length + 16];
        }
        [result appendString:[text substringWithRange:NSMakeRange(runStart, i - runStart)]];
        [result appendString:replacement];
        runStart = i + 1;
    }
    if (result == nil) {
        return text;   // 置き換える文字が無かった
    }
    [result appendString:[text substringWithRange:NSMakeRange(runStart, length - runStart)]];
    return result;
}

// ふつうの文字の部分（タブは <w:tab/> に分ける）
static void AWAppendRun(NSMutableString *xml, NSString *text)
{
    NSArray *pieces = [text componentsSeparatedByString:@"\t"];
    unsigned int i;
    [xml appendString:@"<w:r>"];
    for (i = 0; i < [pieces count]; i++) {
        if (i > 0) {
            [xml appendString:@"<w:tab/>"];
        }
        NSString *piece = [pieces objectAtIndex:i];
        if ([piece length] > 0) {
            [xml appendFormat:@"<w:t xml:space=\"preserve\">%@</w:t>", AWEscapeXML(piece)];
        }
    }
    [xml appendString:@"</w:r>"];
}

// 1 段落分の XML。styleId が nil なら本文。segments は AWRuby の切れはし、size はその段落の字の大きさ（半ポイント）
static void AWAppendParagraph(NSMutableString *xml, NSArray *segments, NSString *styleId, BOOL pageBreak, int size)
{
    [xml appendString:@"<w:p>"];
    if (styleId != nil || pageBreak) {
        [xml appendString:@"<w:pPr>"];
        if (styleId != nil) {
            [xml appendFormat:@"<w:pStyle w:val=\"%@\"/>", styleId];
        }
        if (pageBreak) {
            [xml appendString:@"<w:pageBreakBefore/>"];
        }
        [xml appendString:@"</w:pPr>"];
    }
    unsigned int i;
    for (i = 0; i < [segments count]; i++) {
        NSDictionary *segment = [segments objectAtIndex:i];
        NSString *text = [segment objectForKey:AW_RUBY_TEXT];
        NSString *ruby = [segment objectForKey:AW_RUBY_RUBY];
        if (ruby == nil) {
            AWAppendRun(xml, text);
            continue;
        }
        // ルビ（Word の w:ruby）。ルビの字は本文の半分、親文字の上（縦書きなら右）に付ける
        int rubySize = MAX(6, size / 2);
        [xml appendFormat:@"<w:r><w:ruby><w:rubyPr><w:rubyAlign w:val=\"distributeSpace\"/>"
            "<w:hps w:val=\"%d\"/><w:hpsRaise w:val=\"%d\"/><w:hpsBaseText w:val=\"%d\"/>"
            "<w:lid w:val=\"ja-JP\"/></w:rubyPr>"
            "<w:rt><w:r><w:rPr><w:sz w:val=\"%d\"/></w:rPr><w:t>%@</w:t></w:r></w:rt>"
            "<w:rubyBase><w:r><w:t>%@</w:t></w:r></w:rubyBase></w:ruby></w:r>",
            rubySize, MAX(2, size - 3), size, rubySize, AWEscapeXML(ruby), AWEscapeXML(text)];
    }
    [xml appendString:@"</w:p>"];
}

@implementation AWDocxExporter

+ (AWPageSetup)pageSetupForLayout:(AWExportLayout)layout
{
    return AWSetupForLayout(layout);
}

+ (NSString *)fullWidthString:(NSString *)text
{
    unsigned int length = [text length];
    unichar *buffer = (unichar *)malloc(sizeof(unichar) * (length + 1));
    if (buffer == NULL) {
        return text;
    }
    [text getCharacters:buffer];
    BOOL changed = NO;
    unsigned int i;
    for (i = 0; i < length; i++) {
        unichar c = buffer[i];
        if (c >= 0x21 && c <= 0x7E) {
            buffer[i] = c + 0xFEE0;   // 「!」〜「~」を全角の「！」〜「～」に
            changed = YES;
        } else if (c == ' ') {
            buffer[i] = 0x3000;       // 全角の空白
            changed = YES;
        }
    }
    NSString *result = changed ? [NSString stringWithCharacters:buffer length:length] : text;
    free(buffer);
    return result;
}

+ (NSArray *)segmentsForLine:(NSString *)line ruby:(BOOL)ruby fullWidth:(BOOL)fullWidth
{
    NSArray *segments = [AWRuby segmentsOfString:line enabled:ruby];
    if (!fullWidth) {
        return segments;
    }
    NSMutableArray *result = [NSMutableArray arrayWithCapacity:[segments count]];
    unsigned int i;
    for (i = 0; i < [segments count]; i++) {
        NSDictionary *segment = [segments objectAtIndex:i];
        NSString *text = [self fullWidthString:[segment objectForKey:AW_RUBY_TEXT]];
        NSString *rubyText = [segment objectForKey:AW_RUBY_RUBY];
        if (rubyText != nil) {
            [result addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                                  text, AW_RUBY_TEXT, [self fullWidthString:rubyText], AW_RUBY_RUBY, nil]];
        } else {
            [result addObject:[NSDictionary dictionaryWithObject:text forKey:AW_RUBY_TEXT]];
        }
    }
    return result;
}

+ (NSArray *)fontNames
{
    return [NSArray arrayWithObjects:
               AWStr("ヒラギノ明朝（Mac 向け）"),
               AWStr("ＭＳ 明朝（Windows・編集者に送る向け）"), nil];
}

+ (NSArray *)layoutNames
{
    return [NSArray arrayWithObjects:
               AWStr("A4 縦書き（書類）"),
               AWStr("文庫風（縦書き・A6）"),
               AWStr("A4 横書き"), nil];
}

// 本文の XML
+ (NSString *)documentXMLForText:(NSString *)text setup:(AWPageSetup)s
                 includeHeadings:(BOOL)includeHeadings keepHeadings:(NSIndexSet *)keepHeadings chapterBreak:(BOOL)chapterBreak
                       fullWidth:(BOOL)fullWidth
                            ruby:(BOOL)ruby
{
    BOOL toFullWidth = fullWidth && s.vertical;   // 横書きでは全角にしない
    int base = s.fontSize;
    int headingSizes[3] = { base + 7, base + 3, base };
    NSMutableString *xml = [NSMutableString stringWithCapacity:[text length] * 2 + 2000];
    [xml appendString:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
        "<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\" "
        "xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"><w:body>"];

    unsigned int length = [text length];
    NSUInteger lineStart = 0, lineEnd = 0, contentsEnd = 0;
    BOOL anything = NO;          // ここまでに何か書いたか（最初のページの前で改ページしないため）
    BOOL breakPending = NO;      // 見出しを書かないときの改ページを、次の段落に持ち越す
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
                AWAppendParagraph(xml, [self segmentsForLine:title ruby:ruby fullWidth:toFullWidth],
                                  [NSString stringWithFormat:@"Heading%d", level], pageBreak || breakPending,
                                  headingSizes[level - 1]);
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
        AWAppendParagraph(xml, [self segmentsForLine:line ruby:ruby fullWidth:toFullWidth], nil, breakPending, base);
        breakPending = NO;
        anything = YES;
    }

    // 用紙・余白・縦書き・行の送り・ページ番号
    [xml appendFormat:@"<w:sectPr><w:footerReference w:type=\"default\" r:id=\"rIdFooter\"/>"
        "<w:pgSz w:w=\"%d\" w:h=\"%d\"/>"
        "<w:pgMar w:top=\"%d\" w:right=\"%d\" w:bottom=\"%d\" w:left=\"%d\" w:header=\"567\" w:footer=\"454\" w:gutter=\"0\"/>",
        s.pageWidth, s.pageHeight, s.marginTop, s.marginRight, s.marginBottom, s.marginLeft];
    if (s.vertical) {
        [xml appendString:@"<w:textDirection w:val=\"tbRl\"/>"];
    }
    // 原稿用紙のマス目（docGrid）は使わない。LibreOffice が文字を大きく読み替えてしまうため、
    // 行の送りは本文の書式（styles.xml）の行間で決める
    [xml appendString:@"<w:docGrid w:type=\"default\"/></w:sectPr></w:body></w:document>"];
    return xml;
}

// ヒラギノの名前を、書き出している Mac に合わせて選ぶ。
//   新しい Mac（ヒラギノ ProN がある）… 英語の名前「Hiragino Mincho ProN」でないと LibreOffice が見つけられない
//   Tiger（ヒラギノ Pro だけ）        … 日本語の名前「ヒラギノ明朝 Pro W3」でないと見つけられず、
//                                      代わりに極太のゴシック（角ゴ Std W8）で表示されてしまう
// （このクラスは画面の部品を使わないので、NSFont は名前で探して、ある時だけ使う）
+ (BOOL)hasHiraginoProN
{
    Class fontClass = NSClassFromString(@"NSFont");
    if (fontClass == nil) {
        return YES;
    }
    // fontWithName:size: は大きさが小数（float）なので、performSelector では正しく渡せない。
    // 型をはっきり書いて呼ぶ
    id (*send)(id, SEL, NSString *, float) = (id (*)(id, SEL, NSString *, float))objc_msgSend;
    return send(fontClass, @selector(fontWithName:size:), @"HiraMinProN-W3", 12.0f) != nil;
}

// 本文と見出しのフォントの名前（ヒラギノの名前の書き方は hasHiraginoProN を参照）
+ (NSString *)bodyFontNameFor:(AWExportFont)font
{
    if (font == AWFontMS) {
        return AWStr("ＭＳ 明朝");
    }
    return [self hasHiraginoProN] ? @"Hiragino Mincho ProN" : AWStr("ヒラギノ明朝 Pro W3");
}

+ (NSString *)headingFontNameFor:(AWExportFont)font
{
    if (font == AWFontMS) {
        return AWStr("ＭＳ ゴシック");
    }
    return [self hasHiraginoProN] ? @"Hiragino Kaku Gothic ProN" : AWStr("ヒラギノ角ゴ Pro W3");
}

// 書式（フォント・大きさ・見出し）の XML
+ (NSString *)stylesXMLForSetup:(AWPageSetup)s font:(AWExportFont)font
{
    NSString *bodyFont = [self bodyFontNameFor:font];
    NSString *headFont = [self headingFontNameFor:font];
    int base = s.fontSize;   // 本文の文字の大きさ（半ポイント）
    NSMutableString *xml = [NSMutableString string];
    [xml appendString:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
        "<w:styles xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">"];
    // 本文：明朝。行間は行の送り（docGrid）に合わせる
    [xml appendFormat:@"<w:docDefaults><w:rPrDefault><w:rPr>"
        "<w:rFonts w:ascii=\"Century\" w:hAnsi=\"Century\" w:eastAsia=\"%@\" w:cs=\"Century\"/>"
        "<w:kern w:val=\"2\"/><w:sz w:val=\"%d\"/><w:szCs w:val=\"%d\"/><w:lang w:val=\"en-US\" w:eastAsia=\"ja-JP\"/>"
        "</w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:widowControl w:val=\"0\"/><w:jc w:val=\"both\"/>"
        "<w:spacing w:after=\"0\" w:line=\"240\" w:lineRule=\"auto\"/></w:pPr></w:pPrDefault></w:docDefaults>",
        AWEscapeXML(bodyFont), base, base];
    // 本文の行の送り（atLeast：少なくともこの間隔。フォントが大きめのときは広げて、字の端が切れないようにする）
    [xml appendFormat:@"<w:style w:type=\"paragraph\" w:default=\"1\" w:styleId=\"Normal\"><w:name w:val=\"Normal\"/><w:qFormat/>"
        "<w:pPr><w:spacing w:after=\"0\" w:line=\"%d\" w:lineRule=\"atLeast\"/></w:pPr></w:style>", s.linePitch];
    // 見出し 1〜3：ゴシックの太字。Word のナビゲーション（見出しの一覧）に出るよう、outlineLvl をつける
    int sizes[3] = { base + 7, base + 3, base };
    int i;
    for (i = 0; i < 3; i++) {
        [xml appendFormat:@"<w:style w:type=\"paragraph\" w:styleId=\"Heading%d\">"
            "<w:name w:val=\"heading %d\"/><w:basedOn w:val=\"Normal\"/><w:next w:val=\"Normal\"/><w:qFormat/>"
            "<w:pPr><w:keepNext/><w:spacing w:before=\"%d\" w:after=\"%d\" w:line=\"240\" w:lineRule=\"auto\"/><w:outlineLvl w:val=\"%d\"/></w:pPr>"
            "<w:rPr><w:rFonts w:ascii=\"Arial\" w:hAnsi=\"Arial\" w:eastAsia=\"%@\"/><w:b/><w:sz w:val=\"%d\"/><w:szCs w:val=\"%d\"/></w:rPr>"
            "</w:style>",
            i + 1, i + 1, (i == 0) ? 240 : 120, 120, i,
            AWEscapeXML(headFont), sizes[i], sizes[i]];
    }
    [xml appendString:@"</w:styles>"];
    return xml;
}

+ (NSString *)footerXML
{
    return @"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
        "<w:ftr xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">"
        "<w:p><w:pPr><w:jc w:val=\"center\"/></w:pPr>"
        "<w:r><w:fldChar w:fldCharType=\"begin\"/></w:r>"
        "<w:r><w:instrText xml:space=\"preserve\"> PAGE </w:instrText></w:r>"
        "<w:r><w:fldChar w:fldCharType=\"separate\"/></w:r>"
        "<w:r><w:t>1</w:t></w:r>"
        "<w:r><w:fldChar w:fldCharType=\"end\"/></w:r>"
        "</w:p></w:ftr>";
}

+ (NSString *)coreXMLWithTitle:(NSString *)title
{
    NSString *now = [[NSCalendarDate calendarDate] descriptionWithCalendarFormat:@"%Y-%m-%dT%H:%M:%SZ"
                                                                        timeZone:[NSTimeZone timeZoneWithName:@"UTC"]
                                                                          locale:nil];
    return [NSString stringWithFormat:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
        "<cp:coreProperties xmlns:cp=\"http://schemas.openxmlformats.org/package/2006/metadata/core-properties\" "
        "xmlns:dc=\"http://purl.org/dc/elements/1.1/\" xmlns:dcterms=\"http://purl.org/dc/terms/\" "
        "xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\">"
        "<dc:title>%@</dc:title><dc:creator>LightWriter</dc:creator>"
        "<dcterms:created xsi:type=\"dcterms:W3CDTF\">%@</dcterms:created>"
        "</cp:coreProperties>", AWEscapeXML(title), now];
}

// フォルダを作る（途中のフォルダも順に作る）
+ (BOOL)makeFolder:(NSString *)folder
{
    NSFileManager *manager = [NSFileManager defaultManager];
    BOOL isFolder = NO;
    if ([manager fileExistsAtPath:folder isDirectory:&isFolder]) {
        return isFolder;
    }
    if (![self makeFolder:[folder stringByDeletingLastPathComponent]]) {
        return NO;
    }
    return [manager createDirectoryAtPath:folder attributes:nil];
}

// 文字列を UTF-8 でファイルに書く（フォルダも作る）
+ (BOOL)writeString:(NSString *)string toPath:(NSString *)path
{
    if (![self makeFolder:[path stringByDeletingLastPathComponent]]) {
        return NO;
    }
    return [[string dataUsingEncoding:NSUTF8StringEncoding] writeToFile:path atomically:NO];
}

+ (BOOL)exportText:(NSString *)text
             title:(NSString *)title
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
    NSTimeInterval start = AWNow();
    NSFileManager *manager = [NSFileManager defaultManager];
    NSString *zipTool = @"/usr/bin/zip";
    if (![manager isExecutableFileAtPath:zipTool]) {
        if (message != NULL) {
            *message = AWStr("この Mac には zip（ファイルをまとめる道具）が見つかりませんでした。");
        }
        return NO;
    }

    // 作業用のフォルダに部品を書き、zip でまとめてから、できあがりを置き場所へ移す
    NSString *work = [NSTemporaryDirectory() stringByAppendingPathComponent:
                         [NSString stringWithFormat:@"LightWriter-export-%d-%.0f",
                             [[NSProcessInfo processInfo] processIdentifier], AWNow() * 1000.0]];
    AWPageSetup setup = AWSetupForLayout(layout);
    BOOL ok = YES;
    ok = ok && [self writeString:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
        "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">"
        "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>"
        "<Default Extension=\"xml\" ContentType=\"application/xml\"/>"
        "<Override PartName=\"/word/document.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml\"/>"
        "<Override PartName=\"/word/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml\"/>"
        "<Override PartName=\"/word/footer1.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml\"/>"
        "<Override PartName=\"/docProps/core.xml\" ContentType=\"application/vnd.openxmlformats-package.core-properties+xml\"/>"
        "</Types>"
                          toPath:[work stringByAppendingPathComponent:@"[Content_Types].xml"]];
    ok = ok && [self writeString:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
        "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
        "<Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"word/document.xml\"/>"
        "<Relationship Id=\"rId2\" Type=\"http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties\" Target=\"docProps/core.xml\"/>"
        "</Relationships>"
                          toPath:[work stringByAppendingPathComponent:@"_rels/.rels"]];
    ok = ok && [self writeString:@"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
        "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
        "<Relationship Id=\"rIdStyles\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/>"
        "<Relationship Id=\"rIdFooter\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer\" Target=\"footer1.xml\"/>"
        "</Relationships>"
                          toPath:[work stringByAppendingPathComponent:@"word/_rels/document.xml.rels"]];
    ok = ok && [self writeString:[self coreXMLWithTitle:title]
                          toPath:[work stringByAppendingPathComponent:@"docProps/core.xml"]];
    ok = ok && [self writeString:[self stylesXMLForSetup:setup font:font]
                          toPath:[work stringByAppendingPathComponent:@"word/styles.xml"]];
    ok = ok && [self writeString:[self footerXML]
                          toPath:[work stringByAppendingPathComponent:@"word/footer1.xml"]];
    ok = ok && [self writeString:[self documentXMLForText:text setup:setup
                                          includeHeadings:includeHeadings keepHeadings:keepHeadings chapterBreak:chapterBreak
                                                fullWidth:fullWidth
                                                     ruby:ruby]
                          toPath:[work stringByAppendingPathComponent:@"word/document.xml"]];
    if (!ok) {
        [manager removeFileAtPath:work handler:nil];
        if (message != NULL) {
            *message = AWStr("書き出しの途中のファイルを作れませんでした。");
        }
        return NO;
    }

    // zip でまとめる（-X：Mac 独自の情報を入れない、-D：フォルダだけの項目を入れない、-r：フォルダの中も、-q：途中の表示をしない）
    NSString *zipped = [work stringByAppendingPathComponent:@"out.docx"];
    NSTask *task = [[[NSTask alloc] init] autorelease];
    [task setLaunchPath:zipTool];
    [task setCurrentDirectoryPath:work];
    [task setArguments:[NSArray arrayWithObjects:@"-q", @"-X", @"-D", @"-r", zipped,
                           @"[Content_Types].xml", @"_rels", @"docProps", @"word", nil]];
    [task launch];
    [task waitUntilExit];
    if ([task terminationStatus] != 0 || ![manager fileExistsAtPath:zipped]) {
        [manager removeFileAtPath:work handler:nil];
        if (message != NULL) {
            *message = AWStr("zip でまとめるところで失敗しました。");
        }
        return NO;
    }

    // 置き場所へ移す（同じ名前のファイルがあれば、保存の画面で「置き換える」を選んだので消す）
    if ([manager fileExistsAtPath:path]) {
        [manager removeFileAtPath:path handler:nil];
    }
    ok = [manager movePath:zipped toPath:path handler:nil];
    if (!ok) {
        ok = [manager copyPath:zipped toPath:path handler:nil];   // 別のディスクへは移せないことがあるのでコピー
    }
    [manager removeFileAtPath:work handler:nil];
    if (!ok && message != NULL) {
        *message = AWStr("書き出したファイルを、選んだ場所に置けませんでした。");
    }
    NSLog(@"[AW] export docx: %.3f sec (%@)", AWNow() - start, [path lastPathComponent]);
    return ok;
}

@end
