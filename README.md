# LD-hdd
LSX-Dodgers HDD Controller

# 概要
LD-hdd は、X1用のOS、LSX-DodgersにてHDDを扱うためのプログラムです。
実HDDには対応しておらず、エミュレータ、または、BulePill基板を内蔵したSASIカードでの運用を想定しています。

## 対応する LSX-Dodgers

| 対象機種 | ドライバ | 対応バージョン |
| --- | --- | --- |
| X1（従来版） | `hdd.com` | 1.58 以降 |
| MZ-2000 | `hddm2k.com` | 1.62 系のうち、BDOS 入口が `D306h` でドライバの内部アドレス定義と一致する MZ-2000 ビルド |
| MZ-700/1500 | `hddm7.com` | 1.64 公開版（`676336b`）。同じ 1.64 の再ビルド版は、[DOSを別のソースから再ビルドする場合](#dosを別のソースから再ビルドする場合)を参照 |

## MZ-2000版

MZ-1E30互換のSASI I/Fを搭載した環境で、LSX-Dodgers MZ-2000版をFDDまたはCMTから起動し、`hddm2k.com` を実行します。対応するDOSはBDOS入口が`D306h`のMZ-2000版ビルドです。

```
HDDM2K [unit] [offset] [drive] [/R|/W]
HDDM2K 0 0 C
HDDM2K 0 1 D /W
HDDM2K 0 0 C /R
```

- X1版と同様に、ユニットは `0–3`（`SASI ID × 2 + LUN`）、オフセットは `0–255` の2 MiB単位です。省略時はユニット0、オフセット0、ドライブH:です。VHDにはオフセット0を指定します。`HDDM2K 0 C:` の形式も使えます。
- 空いているDOSドライブに割り当てられます。再実行時は別ドライブへの追加や、HDDに割当済みのドライブの設定変更ができます。FDDやGRAMなどが使用中のドライブは保護します。
- 既定は読み書き可能です。`/R` を指定すると読み取り専用になります。`/W` も明示的な読み書き指定として使用できます。書込みの確認にはイメージの複製を使い、終了前にLSX-Dodgersでフラッシュしてください。

FAT12/FAT16のBPBからドライブ設定を組み立てます。RAW、MBR第1パーティション付きVHD、X1版と同じヘッダ位置のDSK/HDI/NHDが対象です。論理セクタは256・512・1024バイトに対応し、2048バイトはX1版と同じくDOSに1024バイト単位で渡します。SASIターゲットが公開する物理ブロックは256バイトです。VHDファイルを開く処理はホストまたはエミュレータが担当します。

指定した位置にBPBがない場合は、FATヘッダと範囲を確認したうえでX1版の旧形式（2 MiBの固定FAT12構成）を使います。FATが2面ある媒体では第1面への書込みを第2面にも反映します。

ドライバが常駐するとTPA上限が768バイト下がります。再実行による追加の常駐領域は不要です。最初の常駐時にDOSビルドを照合し、RAM上のウォームブート用SPも常駐部の下へ切り替えます。

AILZ80ASM v1.0.31で、リポジトリ直下に `hddm2k.com`・LST・SYMを生成します。アセンブラがPATHにない場合は環境変数 `AILZ80ASM` で実行ファイルを指定できます。

```
build_ailz80.bat m2k
sh build_ailz80.sh m2k
```

既存のMZ-2000用D88へ `hddm2k.com` をFAT12ファイルとして追加する場合は、次のツールを使います。入力D88を変更せず、`-o` で指定した新しいD88を作成します。IPLの256バイト物理セクタは保持されます。

```
python add_fat12_file.py disk/ldmz2000.d88 ..\LD-hdd\hddm2k.com -o disk/ldmz2000_hddm2k.d88
```

`--name` を省略するとホストファイル名を8.3形式で登録します。出力したD88を、エミュレータや実機用の `O:\EmuZ2500\FD\LSX\disk` にコピーして使用してください。

Z80エミュレータ上で現行MZ-2000版のDOSコードと模擬SASI装置を組み合わせ、FAT12/FAT16のディレクトリ検索、ファイル読取り、32 MiB境界をまたぐLBA、4種類の論理セクタサイズ、複数割当と再割当、ファイル書込みとFAT二面の同期、ウォームブート、未接続時の復帰を確認しました。MZ-2000実機とMZ-2500のMZ-2000モードでのSASI I/F動作は未確認です。

## MZ-700/1500版

対応するDOSは、LSX-Dodgers 1.64（公開版のコミット `676336b`）のMZ-700/1500版です。

MZ-1E30互換のSASI I/F向けに、MZ-700/1500用のHDDドライバ `hddm7.com` を生成できます。ドライバ本体はMZ-2000版と共通で、DOSのアドレスなどの機種固有定義は `include/ldhdd_target_mz700.inc` にあります。

```
build_ailz80.bat m7
sh build_ailz80.sh m7
```

FDD起動用のIPLとD88は、隣に置いた LSX-Dodgers 側で `python maked88mz.py mz700` を実行して生成します。既定ではこのリポジトリの `hddm7.asm` を、同時に生成したDOSのBPB変換先に合わせてアセンブルし、`disk/ldmz700hdd.d88` に収録します。既存バイナリを使う場合は、適合するドライバを `--driver` で指定します。

### DOSを別のソースから再ビルドする場合

同じ1.64でも、ブランチやアセンブル条件が異なると内部アドレスが変わります。ドライバは機種・バージョンと起動時のジャンプ命令を照合するため、実際に起動するDOSと同じビルドの `M7.SYM` と `M7.LST` を使ってください。

| 定義 | `M7.SYM` のラベル | 1.64公開版 |
| --- | --- | --- |
| `TARGET_BDOS_ENTRY` | `BDOS` | `CF06h` |
| `TARGET_BDOS_BANK_ENTRY` | `IO_BDOS` | `CF09h` |
| `TARGET_BDOS_IMPL` | `BDOS0` | `D449h` |
| `TARGET_BPB2DPB` | `_BPB2DPB` | `F0F1h` |
| `TARGET_BPB2DPB_IMPL` | `BPB2DPB` | `E691h` |

1. `M7.SYM` で表のアドレスを確認し、`M7.LST` で `BDOS` → `IO_BDOS` → `BDOS0` と `_BPB2DPB` → `BPB2DPB` のジャンプ先を確認します。
2. ビルドに合わせて `include/ldhdd_target_mz700.inc` を調整し、`build_ailz80.bat m7` で再生成します。ウォームブートのジャンプ先や命令列が異なる場合は `TARGET_WBOOT_*` も照合してください。別バージョンへ移植する場合は、互換性を確認したうえで BDOS 機能 `6Fh` が `DE` に返すバージョン値に `TARGET_DOS_VERSION` を合わせます。
3. 起動用D88を作る場合は、再生成した `hddm7.com` を収録してイメージを作り直します。

LSX-Dodgers の `MZ2000` マージコミット `a0e00b8` から既定条件で MZ-700/1500 版を生成した場合、`BDOS0` は `D449h`、`BPB2DPB` は `E6A1h` です。ドライバだけを生成する場合は、定義ファイルを編集する代わりに、PowerShellでBPB変換先を上書きできます。

```powershell
AILZ80ASM.exe -f -sym -lst -bin hddm7.com -i hddm7.asm -dl 'M7_BPB2DPB_IMPL=$E6A1'
```

MZ-700/1500での起動とSASI I/Fの動作は未確認です。

---

# オリジナル版の説明（main）

# 使い方
```
  hdd [hdd drive] [offset] [target drive]
    hdd drive:    0 - 3(HD0～HD3) 割り当てるハードディスク番号
    offset:       2MBごとのインデックス(1で2MBの位置、2で4MBの位置を先頭として処理する)
    target drive: A-H 割り当て先のドライブ(デフォルト H)。「:」は必要ないので注意。
```

初回起動で 0xd106 から常駐します。アドレス固定なため、他の常駐プログラムを先に常駐させていると挙動がおかしくなるので、起動直後に実行してください。

実行に成功すると、target driveで指定したドライブ(指定しない場合はH:ドライブ)がHDD用のドライブとして割り当てられます。

ドライブ番号は0から3で、オフセットはHDDを2MBの領域で区切った何番目の領域を使うか、という指定になります。
ただしVer 0.06からWindowsのVHD形式をサポートしており、現在はそちらを使う事を強く推奨しているため、通常、オフセットは指定しないでください。

参考→ [WindowsでのVHDファイルの作り方](https://github.com/tablacus/LSX-Dodgers/issues/4)

VHDファイルをHDDとして割り当てた場合は、VHD内のBPB(BIOS Parameter Block)からDPB情報を設定するため、サイズの違うHDDを柔軟に扱えます。
VHDファイルを使う場合、パラメータのoffset値は0を指定してください。

常駐後、引数を与えて実行する事で、割り当て先ドライブのハードディスクドライブ番号(と、オフセット)を変更出来ます。

複数のtarget driveに対して実行する事で、複数ドライブにHDDを割り当て可能です。

# VHD形式ではない時のHDDマップ(参考)
```
0x0000 -   0x03ff : 予備領域(1KB)
0x0400 -   0x0fff : FAT(3KB)
0x1000 -   0x13ff : 空き(予備？1KB)
0x1400 -   0x2bff : ルートディレクトリ領域(5KB)
0x2c00 - 0x1fffff : データ格納領域(2MB - 11KB)
```

# 謝辞
X1用のSASIドライバは [すーぱーたーぼ @SuperturboZ](https://twitter.com/SuperturboZ) さんの手によるものです。SASIドライバがなければこのプログラムは存在しませんでした。ありがとうございます。

また、LSX-Dodgersの開発者である [Gaku](https://twitter.com/tablacus) さんにより、FAT16対応をはじめ、LSX-Dodgersの怒涛のバージョンアップがなされ、それに伴いLD-hddもあわせて更新いただいております。素晴らしいOSをありがとうございます。

# History

## Target include layout

The common driver source must not contain machine-specific DOS addresses or
SASI I/O addresses. Those values, including DOS implementation entry points
used by compatibility checks, are exported by a target include under
`include/`, and the common source uses the `TARGET_*` and `SASI_*` names.

`include/ldhdd_target_mz2000.inc` is the verified MZ-2000/MZ-1E30 profile.
`include/ldhdd_target_mz700.inc` is the MZ-700/1500 profile using the same
MZ-1E30 SASI hardware. `hddm7.asm` is a thin target wrapper over the common
MZ driver source.
Use `include/ldhdd_target_template.inc` when adding another machine. Resolve
all DOS addresses from that machine's map/symbol information before building;
do not copy MZ-2000 values. The MZ-1E30 polling path currently uses the
`M2K_BUILD` compatibility flag; a future target can replace it with a
capability exported by its target include.

Build the target drivers with:

```
build_ailz80.bat m2k
build_ailz80.bat m7
sh build_ailz80.sh m2k
sh build_ailz80.sh m7
```

* Version 0.14 (2024/4/17)
  * MBR参照対応
* Version 0.13 (2023/11/27)
  * 細かい修正
* Version 0.12 (欠番)
  * セクタバッファが512バイトの場合、1024バイトに拡張する機能を追加
* Version 0.11 (2023/3/7)
  * LSX-Dodgers 1.58に対応しました(1.57以前はVersion 0.10をお使いください)
* Version 0.10 (2022/11/17)
  * LSX-Dodgers 1.52に対応しました
  * MSXのハードディスクに対応しました
* Version 0.09 (2022/9/24)
  * LSX-Dodgers 1.41でのTPA(フリーエリア)増加に対応しました(そのためLSX-Dodgers 1.41以降専用になりました)
  * LSX-Dodgers 1.40以前で使う場合は0.08をお使いください
* Version 0.08 (2022/9/13)
  * 98系の1セクタ2KBのドライブに対応(Gakuさんありがとうございます！)
  * ソースコードの見通しの改善(こちらもGakuさんありがとうございます！)
  * AILZ80ASMでのビルド専用に変更(AASMビルドバッチの削除)
* Version 0.07 (2022/8/24)
  * LSX-Dodgers 1.35以上推奨
  * FAT16対応(512MBまで対応)
* Version 0.06 (2022/8/19)
  * LSX-Dodgers 1.32以上必須
  * VHD形式に対応し、情報をBPBから取得するよう対応(BPBが得られない場合は従来と同様の挙動になります)
  * デフォルトドライブを H: に変更
  * (内部的な変更)論理セクタサイズを512バイトに変更
* Version 0.05 (2022/8/11)
  * 割り当て先ドライブの指定に対応
* Version 0.03 (2022/8/9)
  * LSX-Dodgers 1.29に対応(挙動は変わりません)
* Version 0.02 (2022/8/1)
  * アクセス先ドライブが不定になり正常にHDDを読み書き出来ない問題を仮修正
    * 内部ドライブを強制的にFドライブに固定する事で不具合を暫定回避しました
  * HDD用DPBの調整(セクタ読み書き処理のアドレスを0にしてデフォルトルーチンを使うよう設定)
  * Z80アセンブラ AILZ80ASM に対応( build_ailz80.bat を実行)
* Version 0.01 (2022/8/1)
  * 初版
