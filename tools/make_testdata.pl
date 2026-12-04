#!/usr/bin/perl
# 速度テスト用の日本語テキストを作るスクリプト（Tiger 標準の perl 5.8 で動く）
#
# 使い方:
#   perl tools/make_testdata.pl > testdata.txt          （約 10 万字）
#   perl tools/make_testdata.pl 1000000 > big.txt       （文字数を指定）
#
# 見出しは 100 個（章 10 個 × 小見出し 9 個 + 章見出し 10 個）。
# 見出し記号は #, ##, ###, ■, □ をすべて混ぜて、判定処理の確認にも使えるようにする。
use strict;
use warnings;
use utf8;
binmode(STDOUT, ':utf8');
binmode(STDERR, ':utf8');

my $target   = shift || 100000;   # 目標の文字数（改行を除く）
my $chapters = 10;
my $sections = 9;
my $per_section = int($target / ($chapters * $sections));

# 毎回同じ内容になるように乱数の種を固定する
srand(20261130);

my @themes = qw(
    背景と目的 現状の課題 調査の方法 結果の整理 考察 今後の展望
    予算の見通し 体制と役割 実施計画 まとめ
);
my @subtitles = qw(
    はじめに 経緯 前提条件 対象範囲 用語の整理 聞き取り調査 資料の確認
    比較の観点 想定される問題 改善案 費用 期間 担当者 注意点 補足 参考資料
);
my @subjects = (
    '今回の調査では', 'この点について', '昨年度の報告によれば', '担当者の話では',
    '現場の記録を見ると', '古い資料をたどると', '利用者の立場から考えると',
    '全体の流れとしては', '細かな点を別にすれば', '結論から言うと',
);
my @middles = (
    '作業の手順がまだ十分に整理されておらず', '必要な情報が複数の場所に散らばっており',
    '関係者のあいだで認識のずれが見られ', '従来の方法でもおおむね問題はなく',
    '予定よりも時間がかかる傾向があり', '想定していなかった利用のされ方があり',
    '季節によって状況が大きく変わり', '小さな改善を積み重ねることが有効であり',
);
my @ends = (
    '早めの対応が望ましいと考えられる。', '引き続き様子を見る必要がある。',
    'この点は次の章で詳しく述べる。', '具体的な数字は表にまとめた。',
    '現時点では判断を保留したい。', '改善の余地は大きいと言える。',
    '関係者の合意を得ることが先決である。', '記録を残しておくことが重要である。',
);
# ルビの例（青空文庫形式）。本文にときどき混ぜる
my @ruby = (
    '齟齬《そご》が生じている。', '｜手練手管《てれんてくだ》を尽くした。',
    '逼迫《ひっぱく》した状況である。', '｜帳尻《ちょうじり》を合わせる。',
);

my $total = 0;      # 書き出した文字数（改行を除く）
my $headings = 0;   # 書き出した見出しの数

sub pick { my $list = shift; return $list->[int(rand(scalar @$list))]; }

sub out_line {
    my $line = shift;
    print $line, "\n";
    $total += length($line);
}

sub sentence {
    if (rand() < 0.08) {
        return pick(\@subjects) . pick(\@ruby);
    }
    return pick(\@subjects) . '、' . pick(\@middles) . '、' . pick(\@ends);
}

# 指定した文字数ぶん、段落を書き出す
sub body {
    my $limit = shift;
    my $written = 0;
    while ($written < $limit) {
        my $para = '　';
        my $count = 3 + int(rand(4));
        for (1 .. $count) { $para .= sentence(); }
        out_line($para);
        out_line('');
        $written += length($para);
    }
}

for my $c (1 .. $chapters) {
    # 章見出し：奇数章は「# 」、偶数章は「■」（スペースなし）
    my $mark = ($c % 2) ? '# ' : '■';
    out_line($mark . "第${c}章　" . $themes[$c - 1]);
    out_line('');
    $headings++;

    for my $s (1 .. $sections) {
        # 小見出し：基本は「## 」、3 つおきに「□」、4 つおきに「###」（スペースなし）
        my $mark2 = '## ';
        $mark2 = '□'   if $s % 3 == 0;
        $mark2 = '###' if $s % 4 == 0;
        out_line($mark2 . "${c}.${s}　" . pick(\@subtitles));
        out_line('');
        $headings++;
        body($per_section);
    }
}

print STDERR "文字数（改行を除く）: $total ／ 見出し: $headings 個\n";
