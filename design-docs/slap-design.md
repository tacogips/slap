# slap 基本デザイン

状態: 基本方針は承認済み。詳細は「詳細設計」の節に追記する。

slapは、Odin標準ライブラリの`core:flags`を薄くラップする、型駆動で宣言的な引数パーサー。
対象コンパイラは`mise.toml`で固定した`dev-2026-12`。

## 目的

- AIと人間が、1つの型定義を読むだけでCLIの全体を理解できる。
- 間違いを、実行時より前(コンパイル時かテスト時)に見つける。
- 値の解析は`core:flags`に任せ、slapは足りない部分だけを補う。

## 基本の形

- structが1つのコマンド、unionがサブコマンドの一覧を表す。
- 結果は型付きの値で返す。文字列キーのgetterは作らない。
- 分岐は利用側の`switch`で行う。handlerの登録や`Run()`への値の注入は行わない。

```odin
Priority :: enum { Low, Normal, High }

Add :: struct {
	_:        slap.Cmd        `cmd:"add" args:"hidden" usage:"Add a task."`,
	title:    string          `args:"pos=0,required" usage:"Task title."`,
	priority: Priority        `default:"Normal" usage:"Task priority."`,
	tag:      [dynamic]string `usage:"Tag to attach. Repeatable."`,
}

Done :: struct {
	_:  slap.Cmd `cmd:"done" args:"hidden" usage:"Mark a task as done."`,
	id: int      `args:"pos=0,required" usage:"Task id."`,
}

Command :: union { Add, Done }

main :: proc() {
	switch cmd in slap.parse_or_exit(Command, os.args) {
	case Add:  run_add(cmd)
	case Done: run_done(cmd)
	}
}
```

サブコマンドがないCLIは、unionの代わりにstructを直接渡す。このとき`slap.Cmd`は省略できる。

## 公開API

| 名前 | 役割 |
|---|---|
| `Cmd` | コマンド名と説明を持つマーカー型。structの先頭フィールドに置く |
| `parse` | 値とエラーを返す。出力も終了もしない |
| `parse_or_exit` | `main`用。ヘルプやエラーを出力して終了する |
| `write_help` | 指定したwriterにヘルプを書く |
| `check` | 型定義の誤りを返す。利用側のテストで1回呼ぶ |
| `destroy` | `parse`が確保したメモリを解放する |

これ以外の公開procは増やさない。エラー型など、上のAPIに必要な型は公開してよい。

## タグ

- `args`と`usage`は`core:flags`と同じ意味で使う。slap独自のサブタグは`args`に足さない。
- `cmd:"name"`は`slap.Cmd`フィールドだけに付ける。
- `default:"value"`は、引数で指定されなかったときの値。

`default`は次の型には使えない: 動的配列、map、`^os.File`、`cstring`。`required`との併用も誤りとする。

## 動作

1. 形式はUnix形式に固定する。案内するのは`--name value`と`--name=value`。
2. サブコマンド名は最初の引数と完全一致で比べる。
3. 値は`default`、続いて引数の順に適用する。`required`は引数だけで判定する。
4. `-h`と`--help`は、コマンド一覧と各コマンドの両方で使える。
5. ヘルプには`default`の値とenumの選択肢を自動で表示する。
6. エラーには、原因、対象のコマンド、次に実行するヘルプのコマンドを含める。
7. `overflow`フィールドがない型に`--`が渡されたときは、内部名の`overflow`を見せずに説明する。

| 状況 | 出力先 | 終了コード |
|---|---|---|
| 成功 | なし | 終了しない |
| ヘルプの要求 | stdout | 0 |
| 使い方の誤り | stderr | 2 |

エラー出力の形:

```text
error: The required flag `title` was not set.
hint: run `todo add --help`
```

## `check`が見つけるもの

- 未知のタグ名と、`args`の未知のサブタグ(例: `requird`)
- コマンド名の欠落、空文字、重複。unionのvariantに`slap.Cmd`がない場合も含む
- フラグ名と位置番号の重複、予約名の`help`と`h`
- その型として解釈できない`default`と、`default`を使えない型
- structではないvariant

## メモリの規則

- `parse`の結果が持つ文字列は、引数のsliceか静的なタグを参照する。コピーはしない。
- `default`の文字列に、一時アロケーターのメモリを参照させてはならない。
- 動的配列などの確保には、呼び出し側が渡したアロケーターを使う。
- `parse`は失敗時に空の値を返し、途中で確保したものを解放する。
- エラーメッセージは`context.temp_allocator`に置く。`core:flags`と同じ寿命とする。
- slapはグローバルな状態を持たず、`core:flags`のグローバルなsetterとcheckerも書き換えない。

## 不変条件

- **I1** `parse`が成功したとき、返るunionはnilではなく、最初の引数と同じ名前のvariantを持つ。
- **I2** 引数で指定した値は、必ず`default`より優先される。同じフラグを2回渡すと、後の値になる(動的配列は追加)。
- **I3** `parse`が失敗したとき、値は空で、確保したメモリは残らない。
- **I4** `check`が空文字を返す型では、`parse`は型定義が原因のpanicを起こさない。
- **I5** ヘルプの要求は、`required`の不足より優先される。

## v1に入れないもの

- サブコマンドの前に置く共通フラグ(例: `app --verbose add`)。`core:flags`に途中で解析を止める機能がなく、独自のパーサーが必要になるため。
- サブコマンドの入れ子、別名、シェル補完、manページ
- 環境変数と設定ファイル
- 短縮フラグ。`dev-2026-12`の`core:flags`には`short=C`がない。追加された版に上げるときに再検討する。
- JSON形式のヘルプ。次の段階の候補とする。

## 確認済みの制約

`dev-2026-12`で試して分かったこと。

- `#unroll for`の変数は`intrinsics.type_variant_type_of`に渡せない。unionのvariantは`$I: int`を増やす再帰でたどる。
- unionの`switch`で`case`が足りないと、コンパイルエラーになる。
- enumの値は大文字と小文字を区別する。v1では`core:flags`の動作のままとする。
- `core:flags`の`write_usage`は、`default`もenumの選択肢も表示しない。

## 構成

- `slap/`: パッケージ本体。`core:`、`base:`、`slap/kernel`だけに依存する。
- `slap/kernel/`: Leanで証明する純粋な判定。何にも依存しない。
- `slap/*_test.odin`: 先頭に`#+test`を付けたテスト。
- `examples/todo/`: 上の例を動かせる形にしたもの。

## 詳細設計

「試作で確認」と書いた項目は、リポジトリの外に作った試作の`slap`(約700行)を`dev-2026-12`で動かして確かめた。
試作は通常のテストとAddressSanitizerの両方で成功した。
設計レビューの後に変えた規則は、別の小さな試作(約220行)で同じように確かめた。ただし「先頭フィールドの`required`」は通常のテストだけで確かめた。

### 公開する型とproc

```odin
Cmd :: struct {}

Help_Request :: struct {
	command: string, // 選ばれたコマンド名。一覧のヘルプと、structを直接渡したときは空
}

Usage_Error :: struct {
	command: string,      // 同上
	message: string,      // 利用者に見せる原因。末尾に改行を含まない
	cause:   flags.Error, // core:flagsのエラー。コマンド選択の誤りではnil
}

Error :: union { Help_Request, Usage_Error } // nilが成功

parse :: proc($T: typeid, args: []string, allocator := context.allocator, loc := #caller_location) -> (value: T, err: Error)
parse_or_exit :: proc($T: typeid, args: []string, allocator := context.allocator, loc := #caller_location) -> T
write_help :: proc(w: io.Writer, $T: typeid, program: string, command := "") -> io.Error
check :: proc($T: typeid) -> string
destroy :: proc(value: ^$T, allocator := context.allocator)
```

- 5つのprocすべてに`where intrinsics.type_is_struct(T) || intrinsics.type_is_union(T)`を付ける。
- `parse`の`args`はプログラム名を含まない。`core:flags`の`parse`と同じく`os.args[1:]`を渡す。
- `parse_or_exit`の`args`は`os.args`をそのまま渡す。空なら`assert`で止める。
- `parse`はプログラム名を知らない。そのため`Usage_Error`は`command`だけを持つ。ヒントの行は`parse_or_exit`が組み立てる。
- `message`は`context.temp_allocator`か静的な文字列に置く。`command`は静的なタグを指す。`cause`の文字列も一時的なもの。
- メモリ不足も`Usage_Error`で返す。区別したいときは`cause`の`reason`を見る。

### ファイル

| ファイル | 内容 |
|---|---|
| `slap/slap.odin` | 公開する型とproc、`report_and_exit` |
| `slap/parse.odin` | variantの選択、`default`の適用、エラーの変換 |
| `slap/fields.odin` | タグとフィールドの補助proc、`release_value` |
| `slap/help.odin` | ヘルプの組み立て |
| `slap/check.odin` | `check`の本体 |
| `slap/parse_test.odin` | 選択、`default`、エラーの文言 |
| `slap/memory_test.odin` | 所有権と失敗時の解放 |
| `slap/help_test.odin` | ヘルプの全文比較 |
| `slap/check_test.odin` | `check`の規則 |
| `slap/asan_test.odin` | macOSのAddressSanitizer用のシンボル |
| `examples/todo/main.odin` | 「基本の形」の例 |
| `examples/todo/todo_test.odin` | `slap.check(Command)`が空であること |
| `tests/slap_todo.py` | `todo`を起動し、出力先と終了コードを調べる |

`slap.odin`以外の本体のファイルには`#+private`を付ける。
`Type_Info`の`variant`はポインターのunionである。`case ^runtime.Type_Info_Enum`のように書く。

### variantの選択

`parse`は次の順に動く。

1. `T`がstructなら、コマンド名を空として`parse_struct(T, args, "")`を返す。`Cmd`があっても名前は比べない。
2. `T`がunionで`args`が空なら、`No command was given.`を返す。
3. `args[0]`が`-h`、`--h`、`-help`、`--help`のどれかなら、`Help_Request{}`を返す。`core:flags`が受け付ける4つの形と同じ。
4. `parse_variant(T, 0, args)`でvariantをたどる。

```odin
parse_variant :: proc($T: typeid, $I: int, args: []string, allocator: runtime.Allocator, loc: runtime.Source_Code_Location) -> (value: T, err: Error) {
	when I < intrinsics.type_union_variant_count(T) {
		V :: intrinsics.type_variant_type_of(T, I)
		#assert(intrinsics.type_is_struct(V), "slap: every variant of a command union must be a struct")
		if name, _, ok := command_of(V); ok && name == args[0] {
			variant, variant_err := parse_struct(V, args[1:], name, allocator, loc)
			if variant_err != nil { return {}, variant_err }
			return T(variant), nil
		}
		return parse_variant(T, I + 1, args, allocator, loc)
	} else {
		// Unknown commandのエラーを返す
	}
}
```

- `command_of(type) -> (name, usage: string, ok: bool)`は、先頭フィールドが`Cmd`のときだけ`cmd`と`usage`タグを読む。`cmd`タグがなければ`ok`は偽。
- structではないvariantは、`parse`ではコンパイルエラーになる(試作で確認)。`check`だけを呼ぶときは、`check`が文字列で返す。
- 型を必要としない処理(ヘルプ、`destroy`、`check`の構造検査)は再帰しない。`Type_Info_Union.variants`をループする。
- `#no_nil`のunionも使える。失敗時の「空の値」は`{}`で、最初のvariantのゼロ値になる。

### `default`の適用

`parse_struct`は、同じ`model`に対して`flags.parse`を段階的に呼ぶ。

1. `model`をゼロで始める。
2. `default`を持つフィールドごとに、`default_problem`で型を調べてから`apply_default`を呼ぶ。`validate_args`は偽。
3. 利用者の引数で`flags.parse`を1回呼ぶ。`validate_args`は真、`strict`は真、形式は`.Unix`。
4. 3が成功したら、`missing_first_flag`で先頭フィールドの`required`を調べ直す。理由は「先頭フィールドの`required`」に書く。

`core:flags`は「設定済み」の記録を呼び出しごとに作り直す。
そのため、3の`required`の判定に`default`は影響しない。引数は後から上書きするので、I2も成り立つ。

```odin
apply_default :: proc(model: ^$V, field: reflect.Struct_Field, text: string, allocator: runtime.Allocator, loc: runtime.Source_Code_Location) -> flags.Error {
	flag, name_err := flag_name(field)
	if name_err != nil { return flags.Parse_Error{name_err, "Failed to allocate a flag name."} }
	parts := [?]string{"--", flag, "=", text}
	is_bool := false
	#partial switch _ in field.type.variant { case ^runtime.Type_Info_Boolean: is_bool = true }
	name, alloc_err := strings.concatenate(parts[:4 if is_bool else 2], context.temp_allocator)
	if alloc_err != nil { return flags.Parse_Error{alloc_err, "Failed to allocate a default value."} }
	pair := [?]string{name, text}
	return flags.parse(model, pair[:1 if is_bool else 2], .Unix, false, true, allocator, loc)
}
```

- 値は`--name`と`text`の2つの引数で渡す。`core:flags`は2つ目の引数をそのまま文字列フィールドに入れる。`text`は静的なタグなので、一時メモリを指さない。
- `--name=text`の形では、連結した一時バッファを指してしまう。どちらも試作で確認した。
- 無名のboolだけは`--name=text`で渡す。`--flag`が値を取らないため。boolは文字列を保持しないので安全。
- `distinct bool`は2つの引数で渡す。`core:flags`が値を取るフラグとして扱うため。
- `-`で始まる`default`も2つの引数なら正しく入る(試作で確認)。
- `net.Host_Or_Endpoint`のホスト名も、静的なタグを指す(試作で確認)。

`default_problem(type, text) -> string`は、次のどちらかなら理由を返す。問題がなければ空文字を返す。

- `runtime.type_info_base(type)`が動的配列、map、`cstring`、`^os.File`のどれかである。`distinct`な型も含む。
- `text`が空である。

この検査を`apply_default`の前に行うのは、これらの型では`apply_default`が成功してしまうため。
成功すると、動的配列では引数が`default`の後ろに追加され、I2が破れる(試作で確認)。
`cstring`と`^os.File`では、引数で上書きしたときに`default`の値が漏れる。`core:flags`は、別の呼び出しで作った値の所有を知らないため。
`check`のC13も同じprocを使う。

`flag_name(field) -> (name: string, err: runtime.Allocator_Error)`は、フラグ名を返す。

- `name`サブタグがあれば、その値をそのまま返す。`_`は変えず、確保もしない。
- `name`サブタグがなければ、フィールド名の`_`を`-`に変えて返す。
- これは`core:flags`と同じ規則。`args:"name=my_flag"`は`--my_flag`、フィールド`my_flag`は`--my-flag`になる(試作で確認)。
- ヘルプと`check`は、フラグ名をこのprocで求める。`special_arg`は確保せず、同じ規則でフィールド名と引数の名前を比較する。
- 確保するのはフィールド名の`_`を変えるときだけ。`context.temp_allocator`に確保し、失敗を返す。`strings.replace_all`は失敗を返さないので使わない。
- サブタグは公開されている`flags.get_subtag`で読む。

失敗したとき:

- `default_problem`が理由を返したら、型定義の誤りである。
- `apply_default`の原因が`runtime.Allocator_Error`なら、`model`を解放してエラーを返す。
- `apply_default`のそれ以外の失敗も、型定義の誤りである。

型定義の誤りは、利用者の使い方の誤りとして表示しない。`fmt.panicf`で型名、フィールド名、値を示し、`slap.check`を案内する。

3の`flags.parse`が失敗したとき、4で不足か確保の失敗があったときは、`release_value`で`model`を解放してからエラーを返す。

制限: `core:flags`は、フラグ名を作るときの`context.temp_allocator`の失敗を無視する。一時アロケーターが尽きたときの`core:flags`の動作は保証しない。

### 先頭フィールドの`required`

`core:flags`には、`required`の不足を見落とす不具合がある。
位置引数を`overflow`に入れるとき、`overflow`ではなく番号0のフィールドを「設定済み」と記録する。
そのため、次の型に`a.txt`だけを渡すと、`to`が空のまま成功する(試作で確認)。

```odin
Copy :: struct {
	to:       string `args:"required"`,
	overflow: [dynamic]string,
}
```

先頭が`Cmd`なら、番号0は`Cmd`なので影響はない。`Cmd`を省いたstructのために、`parse_struct`が次のprocで補う。

```odin
missing_first_flag :: proc(type: typeid, args: []string) -> (name: string, missing: bool, err: runtime.Allocator_Error)
```

1. 次のすべてに当てはまるときだけ調べる。1つでも外れたら、不足なしとする。
   - `overflow`という名前のフィールドがある。
   - 先頭フィールドに`required`があり、`pos`がない。
   - 先頭フィールドが無名の動的配列ではない。
2. `flag_name`で先頭フィールドの名前を求める。
3. `special_arg(type, args, name)`が`.Wanted`を返さなければ、不足とする。`special_arg`は「`--`と`---`の検出」で決める。

- `pos`があるフィールドを除く理由: `overflow`に入るのは、すべての`pos`が埋まった後だけである。
- 無名の動的配列を除く理由: `core:flags`は記録ではなく要素の数で判定する。
- 不足なら、`Usage_Error`の`message`は``The required flag `NAME` was not set.``とする。`core:flags`と同じ文言。`cause`は`flags.Validation_Error{message}`。
- `err`がnilでなければ、`apply_default`と同じく`flags.Parse_Error{err, "Failed to allocate a flag name."}`を`cause`とする。
- `flags.parse`が失敗したときは呼ばない。元のエラーを返す。`--help`も先に返るので、I5は変わらない。

制限: 利用者が`flags.register_flag_checker`で登録したcheckerは、同じ不具合により、指定されていない先頭フィールドでも呼ばれることがある。slapはこれを直さない。

### 所有権

| 値 | 確保するもの | `destroy`の動作 |
|---|---|---|
| `string` | なし。引数かタグを参照 | 何もしない |
| `cstring` | `allocator`に複製 | `delete(value, allocator)` |
| `^os.File` | `os.open`のハンドル | nilでなければ`os.close` |
| `[dynamic]T` | `allocator`に配列 | 要素を先に上の規則で解放し、次に配列を解放 |
| map | 確保しない。Unix形式の`core:flags`が拒否する | 対象外 |
| その他 | なし | 何もしない |

- `release_value(ptr, type, allocator)`が唯一の解放処理。`destroy`と`parse`の失敗経路が使う。
- unionなら`reflect.union_variant_typeid`で実際の型を求める。nilなら何もしない。
- フィールドの型は`runtime.type_info_base`で見る。`distinct`な型も同じ規則で解放する。
- 配列は`Raw_Dynamic_Array`の`cap`と`allocator`で解放する。
- `destroy`には`parse`と同じ`allocator`を渡す。解放した後、`value^ = {}`とする。2回呼んでもよい。
- 値の所有者は1つ。コピーした値を両方`destroy`してはならない。
- 所有しない値(例: `os.stdin`)をフィールドに入れた利用者は、`destroy`の前に戻す。
- `parse_or_exit`の結果はプロセスの終了まで使うのが普通。`destroy`は任意とする。

`flags.parse`は失敗しても、それまでに設定した値を`model`に残す。
同じフラグの2回目で置き換えた`cstring`と`^os.File`は、`core:flags`が解放する。
したがって、失敗時に`release_value`を`model`に1回呼べば、残りはなくなる。
`parse`はその後に`{}`を返す。named resultを`defer`で解放してはならない。

試作では、n回目の確保で失敗するアロケーターを、成功するまでnを増やして試した(27回の確保)。漏れも、開いたままのファイルもなかった。

利用者が`flags.register_type_setter`で登録したsetterには、次の制限がある。

- setterが独自に確保したものを、slapは解放しない。
- 基底型が`cstring`、`^os.File`、動的配列の型を扱うsetterは、`context.allocator`で確保した値を入れる。
- 同じフラグが2回渡されたとき、setterが先に入れた`cstring`と`^os.File`は`core:flags`が解放しない。setterが前の値を解放する。

### エラーの文言

`to_error`が`flags.Error`を変換する。文言は英語とする。

| 状況 | `message` | `cause` |
|---|---|---|
| コマンドがない | ``No command was given.`` | nil |
| 先頭が`-`で始まる | ``Expected a command but got `X`.`` | nil |
| 未知のコマンド | ``Unknown command `X`.`` | nil |
| `Parse_Error` | 元の`message`。下の3行の場合だけ置き換える | 元の値 |
| `Validation_Error` | 元の`message` | 元の値 |
| `core:flags`が見落とした先頭フラグの不足 | ``The required flag `NAME` was not set.`` | `flags.Validation_Error` |
| `Open_File_Error` | ``Unable to open `PATH`: TEXT.`` TEXTは`os.error_string` | 元の値 |
| `overflow`がない型への`--` | ``` `--` is not supported here. Use `--name=value` for a value that starts with `-`. ``` | 元の値 |
| `overflow`があり、`--`の後が空 | ``Expected an argument after `--` but none was given.`` | 元の値 |
| `---`、`---=x`など、`Cmd`に一致する引数 | ``Unable to find any flag named `-`.`` | 元の値 |

`flags.Help_Request`は`Help_Request{command}`に変える。

`parse_or_exit`は`Usage_Error`を次の形でstderrに書き、2で終了する。

```text
error: <message>
hint: run `<program> <command> --help`
```

- `<program>`は`os.base(args[0])`。`command`が空なら、前の空白ごと省く。
- `Help_Request`なら`write_help`の内容をstdoutに書き、0で終了する。書き込みの失敗は無視する。

#### `--`と`---`の検出

`core:flags`の元のエラーだけでは、次の2つを正しく説明できない。

- `--`は`overflow`という名前のフラグとして扱われる。利用者が書いた`--overflow`と区別できない。`--title --`の`--`のように、値である場合もある。
- `_: slap.Cmd`のフラグ名は`-`になる。`---`、`--- x`、`---=x`がこれに一致し、`Cmd`という内部の型名がエラーに出る(試作で確認)。

そこで、`reason`が`.Missing_Flag`、`.No_Value`、`.Unsupported_Type`のときだけ`special_arg`を呼ぶ。

```odin
Special_Arg :: enum { None, Separator, Cmd_Marker, Wanted }
special_arg :: proc(type: typeid, args: []string, wanted := "") -> (kind: Special_Arg, index: int)
```

`wanted`は、`missing_first_flag`が探すフラグ名。エラーの変換では渡さない。

これは`core:flags`と同じ規則で引数を先頭から読み、最初に見つけた特別な引数の種類と位置を返す。`.None`のときの位置は-1。

1. `--`なら`.Separator`を返す。
2. `-`で始まらなければ、次へ進む。
3. 先頭の`-`を1つか2つ除き、最初の`=`の前を名前とする。`name`サブタグはそのまま、フィールド名は`_`を`-`として比較する。確保は行わない。その名前のフラグがなければ`.None`を返す。
4. そのフィールドの型が`Cmd`なら`.Cmd_Marker`を返す。
5. `wanted`が空でなく、名前が`wanted`と同じなら`.Wanted`を返す。
6. `=`があるとき、値が空なら`.None`を返す。空でなければ次へ進む。
7. `=`がなければ、取る値の数だけ引数を飛ばす。途中に空の値があれば`.None`を返す。
8. 最後まで見つからなければ`.None`を返す。

取る値の数`values_taken`は、無名のboolが0、`manifold=N`の動的配列がN、数のない`manifold`が`max(int)`、それ以外が1。
残りの引数の数で上限を付け、加算のオーバーフローを防ぐ。

3、6、7で`.None`を返すのは、`strict`の`core:flags`がそこで先に止まるため。`--title= --`を`--`の誤りと取り違えない。
結果によって、次のように分ける。

- `.Separator`で、フラグ名が`flags.INTERNAL_OVERFLOW_FLAG`のフィールドがない: 「サポートしない」の文言。
- `.Separator`で、フィールドがあり、`--`が最後の引数: 「後が空」の文言。
- `.Cmd_Marker`: 未知のフラグの文言。`Cmd`を省いた型で`core:flags`が返す文言と同じになる。
- それ以外: 元の文言。

### ヘルプ

`flags.write_usage`は使わない。`default`とenumの選択肢を足す場所がないため、`slap/help.odin`で組み立てる。
全文を`context.temp_allocator`のbuilderに作り、`io.write_string`で1回で書く。そのエラーを返す。
色は付けない。`args`の`color`は型の検査だけを行い、slapの出力には影響しない。

`command`が空か未知なら一覧を書く。一致すればそのコマンドのヘルプを書く。`T`がstructなら`command`は無視する。

一覧:

```text
Usage: todo <command> [flags]

Commands:
  add   Add a task.
  done  Mark a task as done.

Run `todo <command> --help` for the flags of a command.
```

コマンド:

```text
Usage: todo add <title> [flags]

Add a task.

Flags:
  <title>, --title <string>  Task title. (required)
  --priority <Priority>      Task priority. (default: Normal; one of: Low, Normal, High)
  --tag <string>             Tag to attach. Repeatable. (repeatable)
  -h, --help                 Show this help.
```

必須フラグと`overflow`がある型:

```odin
Copy :: struct {
	_:        slap.Cmd        `cmd:"copy" args:"hidden" usage:"Copy files."`,
	to:       string          `args:"required" usage:"Destination."`,
	overflow: [dynamic]string `usage:"Files to copy."`,
}
```

```text
Usage: todo copy --to <string> [flags] [<string>...]

Copy files.

Flags:
  --to <string>  Destination. (required)
  [<string>...]  Files to copy.
  -h, --help     Show this help.
```

`Usage:`の行は、次の順に並べる。

1. `pos`の番号順に、必須なら`<name>`、任意なら`[<name>]`。
2. `pos`のない必須フラグを宣言順に、`--name <type>`。`Flags:`の左の列と同じ形にする。boolは必須にできないので、値の型は必ず付く。
3. `[flags]`。`-h`があるので常に書く。
4. `overflow`があれば`[<type>...]`。`<type>`は要素の型。例: `[<string>...]`。

必須とは、`required`があり、範囲の下限が1以上であること。
`hidden`のフィールドは、`pos`、必須、`overflow`のどれであっても、`Usage:`にも`Flags:`にも出さない。

`Flags:`の行の規則:

- 宣言順に並べ、最後に`-h, --help`を置く。`Cmd`と`hidden`のフィールドは出さない。
- 左の列は、`pos`があれば`<name>, --name <type>`、なければ`--name <type>`。
- `overflow`も宣言順の位置に1行で出す。左の列は`Usage:`と同じ`[<type>...]`とし、内部名の`--overflow`は書かない。説明は`usage`タグから取る。
- `Cmd`の`args:"hidden"`は、コマンドを一覧から隠さない。`core:flags`のヘルプで隠すためのもの。
- 値の型は`<%v>`で書く。動的配列は要素の型、`^os.File`は`<file>`とする。
- 無名のboolは`--name`と書く。`default`があれば、偽にもできるよう`--name=<bool>`と書く。
- 左の列は最も長い行に合わせ、2文字空ける。
- 複数行の`usage`は各行の前後の空白を除き、説明の列にそろえる。`usage`がなければ説明を空にする。

末尾の括弧には、当てはまるものを次の順に`; `でつなぐ。

| 条件 | 表示 |
|---|---|
| 値のない`required` | `required` |
| `required=N`、`required=N<` | `required, at least N` |
| `required=N<N+1` | `required, exactly N` |
| `required=N<M`(上以外) | `required, N to M-1` |
| `required=<M`、`required=0<M` | `at most M-1` |
| `manifold` | `takes N values` / `takes all following arguments` |
| 動的配列(`overflow`を除く) | `repeatable` |
| `default` | `default: VALUE` |
| enum、その動的配列 | `one of: A, B` |
| enumのbit_set | `comma-separated list of: A, B` |

表の`N`は1以上。`M-1`は計算した数を書く。範囲の上限は`core:flags`と同じく含まないため。例: `required=1<4`は`required, 1 to 3`、`required=<4`は`at most 3`。
`required=0`、`required=0<`、`required=0<1`は`check`が誤りとするので、表示を決めない。
`overflow`にも`required`と`manifold`は付かない。`overflow`の行の括弧に出るのは、enumの選択肢だけ。
enumとbit_setは、`distinct`な型でも基底の型で判定する。
タグの中の`\"`は、`core:reflect`と同じく戻さずに表示する。

### `check`

`check`は見つけた誤りをすべて集め、1行に1つずつ書いて返す。誤りがなければ空文字を返す。
文字列は`context.temp_allocator`に置く。行の形は`型名.フィールド名: 説明`。フィールドに関係しない誤りは`型名: 説明`。

```text
Add.title: unknown `args` subtag `requird`
```

3段階で調べる。

1. **コマンド**: unionのvariantをRTTIで調べる(C1からC3)。
2. **構造**: 各structのタグと型をRTTIで調べる(C4からC12)。`flags`のparserは呼ばない。
3. **試し解析**: 2で誤りがなかったstructだけ、`apply_default`を呼ぶ(C13、C14)。

`core:flags`は型定義の誤りをpanicで知らせる。2が先にすべて見つけるので、3はpanicしない。
3の`model`はフィールドごとに新しく作り、アロケーターには`context.temp_allocator`を使う。
試すたびに、成功しても失敗しても`release_value(&model, type_info_of(V), context.temp_allocator)`を呼ぶ。setterが開いたファイルを残さないため。
3は`parse`と同じ`apply_default`を使う。そのため、`check`と`parse`で`default`の解釈は食い違わない。

| 規則 | 内容 |
|---|---|
| C1 | unionにvariantがある。各variantがstructである |
| C2 | variantの先頭フィールドが`Cmd`で、`cmd`タグを持つ |
| C3 | コマンド名が空ではなく、空白を含まず、`-`で始まらず、重複しない |
| C4 | タグ全体が`key:"value"`の並びとして読める。キーは`args`、`usage`、`cmd`、`default`だけで、同じフィールドに重複しない |
| C5 | `args`のサブタグが`name`、`pos`、`required`、`hidden`、`manifold`、`file`、`perms`、`indistinct`、`color`だけで、重複しない |
| C6 | `Cmd`は先頭だけに置き、フィールド名は`_`とする。`cmd`は`Cmd`だけに付ける。`Cmd`には`default`と、`hidden`以外のサブタグを付けない |
| C7 | `Cmd`以外のフラグ名が空ではなく、空白と`=`を含まず、`-`で始まらず、重複せず、`help`と`h`ではない |
| C8 | フィールド名が`overflow`であることと、フラグ名が`overflow`であることが一致する。`overflow`は無名の動的配列で、`pos`を付けない |
| C9 | `pos`が10進の整数で、0から隙間も重複もなく並ぶ。`pos`と`overflow`は、`parsed_type`が`bit_set`にならない |
| C10 | `reflect.is_boolean`が真の型、`overflow`、`default`のあるフィールドに`required`を付けない。範囲は無名の動的配列だけに付け、`parse_range`が受け付ける |
| C11 | `manifold`は無名の動的配列だけに付け、`pos`や`overflow`と併用しない。値は空か、`parse_count`が受け付ける数。`file`と`perms`は無名の`^os.File`かその無名の動的配列、`color`は`flags.Color_Mode`だけに付ける |
| C12 | コマンドのstructが`#raw_union`ではない。フィールドが下の「使える型」に入り、`using`が付いていない |
| C13 | `default_problem`が空文字を返し、値を解析できる |
| C14 | `indistinct`のない名前付きの型を、`core:flags`か登録済みのsetterが扱える |

structを直接渡すときは、C1からC3を調べない。
structを直接渡すときの`Cmd`は`cmd`タグを省略できる。`usage`はコマンドの説明として使う。
先頭の`Cmd`フィールドには、C4からC6だけを調べる。C7からC14は調べない。

補足:

- C4は`reflect.struct_tag_lookup`と同じ文法で読む。壊れたタグは`core:reflect`が黙って無視するため、ここで見つける。`json`など他のタグも、未知として報告する。
- C4とC5で重複を誤りとする理由: `core:reflect`と`core:flags`は最初の1つだけを使い、残りを黙って無視する(試作で確認)。重複した名前ごとに1回だけ報告する。
- C5のサブタグは、最初の`=`の前の名前で比べる。`required,required=2`も重複である。
- C5は空白を除かない。`"pos=0, required"`の` required`は未知のサブタグである。
- C6で名前を`_`に固定する理由: `core:flags`は`Cmd`も普通のフラグとして扱う。`h`や`help`という名前ならpanicし、`overflow`なら`--`の後の引数を受け取ろうとする(試作で確認)。`title`なら本物の`--title`を隠す。
- C7から`Cmd`を除く理由: `_`のフラグ名は`-`で、C7に反する。名前を固定したので、`Cmd`は他のフラグと重複しない。`---`の扱いは「`--`と`---`の検出」で決めた。
- C7は`flag_name`の結果を比べる。`name=my_flag`とフィールド`my_flag`は、`my_flag`と`my-flag`なので重複しない。`name=_foo`も正しい。
- C8が必要な理由: 位置引数はフィールド名で、`--`はフラグ名で`overflow`を探す。動的配列に限るのは、他の型では余った引数が前の値を黙って上書きするため。
- C9の隙間の禁止: 隙間があると、その番号の引数を受け取るフィールドがない。大きな番号は巨大なビット配列の確保にもつながる。
- C9の`bit_set`の禁止: 位置引数に空文字が渡されると、`core:flags`が範囲外を読んでpanicする(試作で確認)。フラグとしては使える。
- C9の`parsed_type(type, indistinct)`は、`core:flags`が最後に解析する型を返す。動的配列なら要素へ、`indistinct`のある名前付きの型なら基底へ、どちらでもなくなるまで進む。`[dynamic]bit_set[E]`、`indistinct`を付けた`distinct bit_set[E]`、その動的配列のすべてを見つける。
- C10でboolを`reflect.is_boolean`で調べる理由: `core:flags`は`b8`から`b64`と`distinct bool`でもpanicする(試作で確認)。
- C11で「無名の」と限る理由: `distinct ^os.File`に`file`を付けると、`indistinct`があってもpanicする(試作で確認)。
- C12の`using`の禁止: `core:flags`は`using`したstructの中の`overflow`を見つけたつもりになり、不正なメモリを読んで落ちる(試作で確認)。
- C12の`#raw_union`の禁止: フィールドが同じメモリを共有するため、`release_value`が借りた`string`を別のフィールドの`cstring`として解放することがある。直接渡したstructとunionのvariantの両方を拒否し、試し解析を行わない。

`parse_range`と`parse_count`は、範囲と数を解析する。ヘルプも`values_taken`も同じprocを使う。`core:flags`のものは非公開なので、同じ文法で書く。

- 数は`strconv.parse_u64_of_base(text, 10)`で読む。失敗したとき、または`u64(max(int))`を超えるときは誤り。検査してから`int`に変える。
- `parse_range(text) -> (minimum, maximum: int, ok: bool)`: 空なら`1, max(int)`。`N`は`N, max(int)`。`N<M`は、省いた`N`を0、省いた`M`を`max(int)`とする。`<`だけなら誤り。
- その後で、`minimum < maximum`かつ`maximum >= 2`であることを調べる。`minimum`が0で`maximum`が`max(int)`なら、何も制限しないので誤り。
- `parse_count(text) -> (count: int, ok: bool)`: 2以上なら受け付ける。空の`manifold`は「残りすべて」なので、呼ぶ側が先に分ける。

`max(int)`との比較が必要な理由: `core:flags`は`u64`の値をそのまま`int`に変える。
`required=9223372036854775807`と`required=0<9223372036854775808`はpanicする。`manifold=9223372036854775808`は値を1つも取らない(すべて試作で確認)。

使える型は、`usable(type, indistinct, in_array: bool) -> bool`で判定する。最初の`in_array`は偽。次の順に調べる。

1. `^os.File`と`flags.Color_Mode`(型が完全に同じもの)は使える。
2. enumは、名前の有無によらず、基底が組み込みの整数か`rune`なら使える。`distinct`な整数を基底にするとpanicする。
3. enum以外の名前付きの型は、`indistinct`があれば基底の型を、同じ`in_array`で判定する。例外はない。`indistinct`がなければpanicにはならないので使えるとし、C14に任せる。
4. 無名の`bit_set`は、`underlying`がnilか、組み込みの整数か`rune`なら使える。
5. 無名の動的配列は、`in_array`が真なら使えない。偽なら、要素を`in_array`を真にして判定する。
6. `string`、`cstring`、整数、浮動小数、複素数、四元数、bool、`rune`は使える。`string16`と`cstring16`は使えない。
7. それ以外(map、配列、slice、無名のstruct、ポインターなど)は使えない。

- 3に例外がないので、`time.Time`、`datetime.DateTime`、`net.Host_Or_Endpoint`とその動的配列に`indistinct`を付けると、7で誤りになる。`core:flags`は、これらの解析に失敗すると基底のstructやunionを解析しようとしてpanicする(試作で確認)。`indistinct`がなければ使える。
- `in_array`を3でも引き継ぐので、`[dynamic]My_List`(`My_List :: distinct [dynamic]int`)に`indistinct`を付けた入れ子も見つかる。
- `dev-2026-12`では、基底を書かない`bit_set`の`underlying`にも`u8`などが入る(試作で確認)。`core:flags`はnilの場合も扱うので、4はnilも許す。

C14は、フィールドの型か、無名の動的配列の要素が、enum以外の名前付きの型で、`indistinct`がないときに行う。

- `default`があればその値、なければ値`x`で`apply_default`を1回呼ぶ。C13と兼ねる。
- 結果の`reason`が`.Unsupported_Type`なら誤りとし、`args:"indistinct"`を案内する。`default`がないとき、他のエラーは値の問題なので無視する。
- 基底の型では除外しない。`distinct ^os.File`も調べる。`core:flags`は、この型を開かずに`.Unsupported_Type`を返す(試作で確認)。
- `indistinct`があれば、C12が基底の型を調べ終えているので行わない。そのため、`core:flags`が`x`というファイルを開くことはない。
- 利用者のsetterを使う型では、`check`の前に`flags.register_type_setter`を呼ぶ。setterは値`x`を受け取ることがある。setterが作った値は、試し解析の後の`release_value`が解放する。

### テスト

不変条件:

| 不変条件 | テスト |
|---|---|
| I1 | `selects_variant_by_exact_name`、`rejects_unknown_command`、`no_nil_union_selects_variant` |
| I2 | `argument_overrides_default`、`false_overrides_true_default` |
| I3 | `failure_returns_empty_and_releases`、`every_allocation_failure_releases`、`failure_closes_files`、`help_after_partial_values_releases` |
| I4 | `checked_types_never_panic`、`checked_empty_positional_never_panics` |
| I5 | `help_wins_over_required`、`help_without_command` |

`check`の規則:

| 規則 | テスト |
|---|---|
| C1 | `check_reports_non_struct_variant`、`check_reports_empty_union` |
| C2 | `check_reports_missing_cmd` |
| C3 | `check_reports_bad_command_name`、`check_reports_duplicate_command` |
| C4 | `check_reports_unknown_tag`、`check_reports_malformed_tag` |
| C5 | `check_reports_unknown_subtag` |
| C6 | `check_reports_misplaced_cmd`、`check_reports_named_cmd` |
| C7 | `check_reports_bad_flag_name`、`check_reports_duplicate_flag`、`check_reports_reserved_name` |
| C8 | `check_reports_renamed_overflow`、`check_reports_non_array_overflow` |
| C9 | `check_reports_bad_positions`、`check_reports_positional_bit_set` |
| C10 | `check_reports_bad_required`、`check_reports_required_boolean`、`check_reports_bad_range` |
| C11 | `check_reports_bad_manifold`、`check_reports_misplaced_file_and_color` |
| C12 | `check_reports_unsupported_type`、`check_reports_indistinct_core_type`、`check_reports_nested_array`、`check_reports_using_field`、`check_reports_raw_union_struct` |
| C13 | `check_reports_bad_default`、`check_reports_default_on_owned_type` |
| C14 | `check_reports_unhandled_named_type`、`check_accepts_custom_setter`、`check_releases_setter_values` |
| 誤りなし | `check_accepts_valid_types`、`check_reports_all_problems` |

その他:

| 対象 | テスト |
|---|---|
| 文字列の`default`がタグを指す | `string_default_points_to_tag` |
| `check`を通さない型の`default` | `default_problem_covers_owned_types` |
| `name`サブタグの`_` | `name_subtag_is_verbatim` |
| 先頭フィールドの`required` | `first_required_flag_with_overflow`、`first_required_flag_after_bool_or_manifold`、`first_required_flag_matches_cmd_form` |
| フラグが取る値の数 | `values_taken_matches_unix_flags` |
| フラグ名の確保の失敗 | `flag_name_reports_allocation_failure` |
| `destroy` | `destroy_releases_everything`、`destroy_twice_is_safe` |
| `--`の検出 | `separator_without_overflow`、`separator_as_value`、`typed_overflow_flag`、`empty_value_before_separator`、`trailing_separator` |
| `---`の検出 | `cmd_marker_is_unknown_flag`、`cmd_marker_as_value` |
| 文言 | `open_file_error_message`、`command_error_messages`、`usage_error_trims_trailing_newline` |
| ヘルプ | `help_lists_commands`、`help_shows_default_and_choices`、`help_shows_requirements`、`help_shows_required_flag_and_overflow`、`help_hides_hidden`、`help_aligns_multiline_usage` |
| 出力先と終了コード | `tests/slap_todo.py`。「動作」の表の3行と、`error:`と`hint:`の全文を比べる |

書き方:

- `help_after_partial_values_releases`は、`[dynamic]cstring`と`^os.File`を持つ型に`--tag foo --file /dev/null --help`を渡す。結果が`Help_Request`で、値が空で、漏れがないことを調べる。
- `name_subtag_is_verbatim`は、`x: string`に`args:"name=my_flag" default:"v"`を付け、フィールド`my_flag`も持つ型を使う。次のすべてを調べる。
  - `check`が空を返す。
  - 引数がなければ`x`は`v`になる。`--my_flag a`は`x`に、`--my-flag b`は`my_flag`に入る。
  - ヘルプに`--my_flag <string>`と`--my-flag <string>`が出る。
  - `--my_flag --`は値`--`になる。`--my_flag a --`は「サポートしない」の文言になる。
- `first_required_flag_with_overflow`は、`Cmd`のない`Copy`(`to`が先頭で必須、`overflow`あり)を使う。次のすべてを調べる。
  - `check`が空を返す。
  - `a.txt`、`-- a.txt`、`-- --to`は、`to`の不足のエラーになる。値は空で、漏れはない。
  - `--to d a.txt`、`a.txt --to=d`は成功する。
  - `a.txt --help`は`Help_Request`になる。
  - `[dynamic]string`の`tag`を足した型では、`a.txt --tag --to`も不足になる。`--to`は`tag`の値だからである。
  - 先頭が`pos=0,required`の型と、`required`の動的配列の型は、正しい引数で成功する。
- `first_required_flag_matches_cmd_form`は、先頭に`Cmd`を足した型と足さない型に同じ引数を渡し、成功か失敗かが一致することを調べる。引数は、値、空文字、`--`、各フラグの2つの形、`--help`から作る長さ3までのすべての並びとする。
- `check_reports_malformed_tag`は、`args:"pos=0" args:"required"`のようなキーの重複も調べる。
- `check_reports_unknown_subtag`は、`pos=0,pos=1`、`name=a,name=b`、`required,required=2`の重複も調べる。
- `check_reports_named_cmd`は、`h`、`help`、`overflow`、`title`という名前の`Cmd`を調べる。
- `check_reports_positional_bit_set`は、`pos`の`bit_set`、`[dynamic]bit_set`、`indistinct`付きの`distinct bit_set`とその動的配列、`overflow`の要素の`bit_set`を調べる。
- `check_reports_required_boolean`は、`bool`、`b8`、`indistinct`付きの`distinct bool`を調べる。
- `check_reports_bad_range`は、`<`、`0`、`0<`、`0<1`、`3<3`、`abc`、`max(int)`、上限が`max(int)+1`の範囲を調べる。`check_reports_bad_manifold`は、`0`、`1`、`abc`、`max(int)+1`を調べる。
- `check_reports_indistinct_core_type`は、`time.Time`、`datetime.DateTime`、`net.Host_Or_Endpoint`と、その動的配列を調べる。
- `check_reports_unhandled_named_type`は、`distinct ^os.File`とその動的配列も調べる。
- `check_releases_setter_values`は、`distinct ^os.File`を開くsetterを登録し、`check`の前後でファイルの番号が同じかを調べる。
- `default_problem_covers_owned_types`は、`cstring`、`^os.File`、動的配列とその`distinct`な型で、`default_problem`が空でないことを直接調べる。`parse`のpanicそのものは試さない。
- `cmd_marker_is_unknown_flag`は、`---`、`--- x`、`---=x`、`---=`を調べる。`cmd_marker_as_value`は`--title ---`が値になることを調べる。
- `checked_types_never_panic`は、使える型をすべて持つstructに、空文字、符号だけ、不正なUTF-8、桁あふれなどを、`--name=value`と位置引数の両方で渡す。`check`が空であることを先に確かめる。
- `every_allocation_failure_releases`は、n回目で失敗するアロケーターを使い、成功するまでnを増やす。
- ファイルの漏れは、`/dev/null`を開いたときの番号が`parse`の前後で同じかで調べる。番号はプロセスで共有するので、テストは1スレッドで動かす。
- setterを登録するテストは、終わりにnilへ戻す。これも1スレッドが前提。

### モデルと証明

`mise run verify:slap`で確かめる。

| 対象 | ファイル | 確かめること |
|---|---|---|
| `parse`の契約 | `specs/slap_parse.qnt` | I1、I2、I3、I5。長さ4までの引数の並びはVeilですべて調べる |
| モデルと実装の一致 | `tests/slap_model/` | Quintのトレース1,000本(長さ8まで)を`slap.parse`で再生し、値、エラーの種類、残った確保を比べる |
| 純粋な判定 | `slap/kernel/`、`proofs/SlapKernelProofs.lean` | 引数の走査が範囲内で必ず進むこと、`required`の範囲とフラグ名の規則 |

- `slap/kernel/`のLeanの定義は、`raven-ir`がOdinのコードから抽出する。手で直さない。
- 対象にしないもの: I4、`core:flags`とRTTIの内部、値の変換、ファイル、確保の失敗。これらは通常のテストとAddressSanitizerで調べる。
- モデルの型は`examples/todo`の2つのコマンドに限る。引数も15種類に限る。

### リポジトリの検査

`mise.toml`を次のように変える。

- `verify:packages`に3行を足す。`slap`が`core:`、`base:`、`slap/kernel`だけに依存し、テストのファイルが本体に混ざらないことを調べる。

  ```sh
  python "$deps" slap/kernel --forbid-tests-under slap/kernel --forbid quint-odin --forbid vendor/raven
  python "$deps" slap --require slap/kernel --forbid-tests-under slap --forbid counter --forbid quint-odin --forbid lean-odin --forbid ir --forbid replay --forbid src --forbid examples --forbid vendor/raven
  python "$deps" examples/todo --require slap --forbid-tests-under slap --forbid-tests-under examples/todo
  ```

- `verify:safety`に、コンパイラの追加検査を足す。`check.py`は新しいファイルを自動で調べるので、変更しない。

  ```sh
  odin check slap -no-entry-point -vet -vet-nil-deref -vet-uninitialized -vet-atomic-access
  odin check examples/todo -vet -vet-nil-deref -vet-uninitialized -vet-atomic-access
  ```

- `test:slap`を新しく作り、`test`の`depends`に加える。

  ```sh
  set -eu
  flags="-vet -o:none -define:ODIN_TEST_THREADS=1 -define:ODIN_TEST_FAIL_ON_BAD_MEMORY=true"
  python -B scripts/odin-build.py test slap $flags
  ASAN_OPTIONS=detect_stack_use_after_return=1 python -B scripts/odin-build.py test slap $flags -debug -sanitize:address
  python -B scripts/odin-build.py test examples/todo $flags
  python -B scripts/odin-build.py build examples/todo -o:none
  python -B tests/slap_todo.py
  ```

`tests/slap_todo.py`は、`scripts/odin_paths.py`の`build_dir`で`todo`の場所を求める。
`asan_test.odin`は`.agents/odin-safety/examples/asan_darwin.odin`の`when`ブロックを写し、`#+test`と`#+build darwin`を付ける。

### 確認したこと

試作と小さなプログラムで、次を確かめた。

- `--name=value`の`default`は一時バッファを指し、2つの引数の形はタグを指す。
- 別々の`flags.parse`の呼び出しで、`default`は`required`を満たさない。
- `flags.parse`は次の型定義でpanicする: map、`string16`、配列、無名のstruct、予約名、`distinct`な整数を基底とするenum、`indistinct`を付けたstruct。
- `indistinct`のない未知の名前付きの型は、panicではなく`.Unsupported_Type`になる。
- 位置引数の`bit_set`と、`bit_set`を要素とする`overflow`は、空文字でpanicする。`[dynamic]bit_set`と、`indistinct`付きの`distinct bit_set`も同じ。
- `indistinct`付きの`time.Time`、`datetime.DateTime`、`net.Host_Or_Endpoint`は、不正な値でpanicする。`indistinct`がなければ、空文字や不正なUTF-8でもpanicしない。
- 新しい`usable`、`parsed_type`、`parse_range`、`parse_count`、`default_problem`、`special_arg`は、上の型と引数を期待どおりに分ける。
- 途中まで値を作った後の`--help`と、試し解析でファイルを開くsetterは、解放の後にメモリもファイルも残さない。
- `name`サブタグの`_`は変わらず、フィールド名の`_`だけが`-`になる。`name=_foo`は`--_foo`で渡せる。
- タグのキーとサブタグの重複は、コンパイルエラーにもpanicにもならない。最初の1つだけが使われる。
- 位置引数が`overflow`に入ると、`core:flags`は先頭フィールドの`required`の不足を見落とす。`missing_first_flag`を足すと、先頭に`Cmd`を置いた型と成功か失敗かが一致する。2組の型で、長さ4までの引数の並び38,726通りを比べた。補わない場合は2,882通りで食い違った。この確認は通常のテストとメモリの追跡で行い、AddressSanitizerは使っていない。
- `flags.parse`は、`--`の後が空なら、`overflow`があっても`.No_Value`を返す。
- `#+test`を付けたファイルは、`-build-mode:obj`の依存の一覧に出ない。
- 「基本の形」の例は、変更なしでコンパイルでき、上のヘルプとエラーを出す。
