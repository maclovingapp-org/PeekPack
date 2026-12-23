import Foundation

/// How a language is scanned. Most languages use the generic scanner with their own words and
/// delimiters; a few are shaped so differently that they get a scanner of their own.
public enum ScanMode: String, Sendable {
    case generic, markup, css, diff, ini, markdown, yaml, toml, json, plain
}

public struct StringRule: Sendable, Hashable {
    public let open: String
    public let close: String
    public let escape: Character?
    public let multiline: Bool

    public init(_ open: String, _ close: String? = nil, escape: Character? = "\\", multiline: Bool = false) {
        self.open = open
        self.close = close ?? open
        self.escape = escape
        self.multiline = multiline
    }
}

public struct CommentPair: Sendable, Hashable {
    public let open: String
    public let close: String
    public init(_ open: String, _ close: String) { self.open = open; self.close = close }
}

/// A language PeekPack colours. Matched by file name extension or by exact file name.
public struct Language: Sendable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let extensions: [String]
    public let fileNames: [String]
    public let mode: ScanMode
    let lineComments: [String]
    let blockComments: [CommentPair]
    let nestedComments: Bool
    let strings: [StringRule]
    let keywords: Set<String>
    let types: Set<String>
    let literals: Set<String>
    let builtins: Set<String>
    let caseInsensitive: Bool
    let attributePrefix: Character?
    let preprocessorPrefix: Character?
    let variablePrefixes: Set<Character>
    let identifierExtras: Set<Character>
    let capitalizedAreTypes: Bool
    let lineCommentsOnlyAtLineStart: Bool

    init(
        _ id: String, _ name: String,
        ext: [String] = [], files: [String] = [],
        mode: ScanMode = .generic,
        line: [String] = [], block: [CommentPair] = [], nested: Bool = false,
        strings: [StringRule] = [StringRule("\""), StringRule("'")],
        keywords: String = "", types: String = "", literals: String = "", builtins: String = "",
        caseInsensitive: Bool = false,
        attribute: Character? = nil, preprocessor: Character? = nil,
        variables: Set<Character> = [], identifierExtras: Set<Character> = [],
        capitalizedTypes: Bool = false, lineCommentsAtStart: Bool = false
    ) {
        self.id = id
        self.name = name
        self.extensions = ext
        self.fileNames = files
        self.mode = mode
        self.lineComments = line
        self.blockComments = block
        self.nestedComments = nested
        self.strings = strings.sorted { $0.open.count > $1.open.count }
        let fold: (String) -> Set<String> = { words in
            Set(words.split(whereSeparator: { $0 == " " || $0 == "\n" }).map { caseInsensitive ? $0.lowercased() : String($0) })
        }
        self.keywords = fold(keywords)
        self.types = fold(types)
        self.literals = fold(literals)
        self.builtins = fold(builtins)
        self.caseInsensitive = caseInsensitive
        self.attributePrefix = attribute
        self.preprocessorPrefix = preprocessor
        self.variablePrefixes = variables
        self.identifierExtras = identifierExtras
        self.capitalizedAreTypes = capitalizedTypes
        self.lineCommentsOnlyAtLineStart = lineCommentsAtStart
    }

    public static func == (lhs: Language, rhs: Language) -> Bool { lhs.id == rhs.id }
    public func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

// MARK: - Shared word lists

private let cFamilyKeywords = "auto break case const continue default do else enum extern for goto if inline register restrict return sizeof static struct switch typedef union volatile while _Alignas _Alignof _Atomic _Generic _Noreturn _Static_assert _Thread_local"
private let cTypes = "char double float int long short signed unsigned void bool size_t ssize_t int8_t int16_t int32_t int64_t uint8_t uint16_t uint32_t uint64_t uintptr_t intptr_t ptrdiff_t FILE wchar_t"
private let cppKeywords = cFamilyKeywords + " alignas alignof and asm catch class concept consteval constexpr constinit co_await co_return co_yield decltype delete explicit export friend mutable namespace new noexcept not operator or private protected public requires static_assert static_cast dynamic_cast reinterpret_cast const_cast template this thread_local throw try typeid typename using virtual xor override final"
private let cppTypes = cTypes + " string vector map set unordered_map unordered_set shared_ptr unique_ptr weak_ptr optional variant array span string_view char8_t char16_t char32_t"
private let cLiterals = "NULL true false nullptr"
private let cStrings = [StringRule("\""), StringRule("'")]
private let slashComments = ["//"]
private let cBlock = [CommentPair("/*", "*/")]

private let jsKeywords = "async await break case catch class const continue debugger default delete do else export extends finally for from function get if import in instanceof let new of return set static super switch this throw try typeof var void while with yield as"
private let jsLiterals = "true false null undefined NaN Infinity"
private let jsBuiltins = "console window document Math JSON Object Array String Number Boolean Promise Map Set Symbol Date RegExp Error require module exports process globalThis"
private let jsStrings = [StringRule("\""), StringRule("'"), StringRule("`", multiline: true)]
private let tsExtras = " abstract declare enum implements interface keyof namespace private protected public readonly type infer is satisfies override unique asserts"
private let tsTypes = "any boolean number string symbol unknown never object void bigint Record Partial Readonly Pick Omit Array Promise"

private let hashLine = ["#"]

// MARK: - The languages

public extension Language {
    static let all: [Language] = [
        Language("swift", "Swift", ext: ["swift"],
                 line: slashComments, block: cBlock, nested: true,
                 strings: [StringRule("#\"\"\"", "\"\"\"#", multiline: true), StringRule("\"\"\"", multiline: true), StringRule("#\"", "\"#"), StringRule("\"")],
                 keywords: "actor any associatedtype async await break case catch class consume continue convenience default defer deinit didSet do dynamic else enum extension fallthrough fileprivate final for func get guard if import in indirect infix init inout internal is isolated lazy let macro mutating nonisolated nonmutating open operator optional override package postfix precedencegroup prefix private protocol public repeat required rethrows return self Self set some static struct subscript super switch throw throws try typealias unowned var weak where while willSet sending borrowing consuming",
                 types: "Int Int8 Int16 Int32 Int64 UInt UInt8 UInt16 UInt32 UInt64 Double Float Bool String Character Array Dictionary Set Optional Result Void Never Any AnyObject Error URL Data Date",
                 literals: "true false nil", attribute: "@", preprocessor: "#", capitalizedTypes: true),
        Language("objc", "Objective-C", ext: ["m", "mm"],
                 line: slashComments, block: cBlock, strings: [StringRule("@\"", "\""), StringRule("\""), StringRule("'")],
                 keywords: cFamilyKeywords + " self super id instancetype nonatomic atomic strong weak copy assign readonly readwrite nullable nonnull @interface @implementation @end @property @synthesize @protocol @class @selector @import @autoreleasepool @try @catch @finally @throw @optional @required in out",
                 types: cTypes + " BOOL NSString NSInteger NSUInteger CGFloat NSArray NSDictionary NSObject SEL Class IMP",
                 literals: cLiterals + " YES NO nil Nil", attribute: "@", preprocessor: "#", capitalizedTypes: true),
        Language("c", "C", ext: ["c", "h"],
                 line: slashComments, block: cBlock, strings: cStrings,
                 keywords: cFamilyKeywords, types: cTypes, literals: cLiterals, preprocessor: "#"),
        Language("cpp", "C++", ext: ["cpp", "cc", "cxx", "c++", "hpp", "hh", "hxx", "h++", "ipp", "tpp", "ino"],
                 line: slashComments, block: cBlock, strings: [StringRule("R\"(", ")\"", escape: nil, multiline: true), StringRule("\""), StringRule("'")],
                 keywords: cppKeywords, types: cppTypes, literals: cLiterals, preprocessor: "#", capitalizedTypes: true),
        Language("csharp", "C#", ext: ["cs", "csx"],
                 line: slashComments, block: cBlock, strings: [StringRule("@\"", "\"", escape: nil, multiline: true), StringRule("$\"", "\""), StringRule("\"\"\"", multiline: true), StringRule("\""), StringRule("'")],
                 keywords: "abstract as async await base break case catch checked class const continue default delegate do else enum event explicit extern finally fixed for foreach get goto if implicit in init interface internal is lock namespace new operator out override params partial private protected public readonly record ref required return sealed set sizeof stackalloc static struct switch this throw try typeof unchecked unsafe using var virtual void volatile when where while with yield",
                 types: "bool byte char decimal double dynamic float int long nint nuint object sbyte short string uint ulong ushort Task List Dictionary IEnumerable String",
                 literals: "true false null", preprocessor: "#", capitalizedTypes: true),
        Language("java", "Java", ext: ["java"],
                 line: slashComments, block: cBlock, strings: [StringRule("\"\"\"", multiline: true), StringRule("\""), StringRule("'")],
                 keywords: "abstract assert break case catch class const continue default do else enum extends final finally for goto if implements import instanceof interface native new package private protected public return static strictfp super switch synchronized this throw throws transient try var void volatile while record sealed permits yield non-sealed",
                 types: "boolean byte char double float int long short String Object Integer Long Double List Map Set Optional",
                 literals: "true false null", attribute: "@", capitalizedTypes: true),
        Language("kotlin", "Kotlin", ext: ["kt", "kts"],
                 line: slashComments, block: cBlock, nested: true, strings: [StringRule("\"\"\"", escape: nil, multiline: true), StringRule("\""), StringRule("'")],
                 keywords: "abstract actual annotation as break by catch class companion const constructor continue crossinline data do dynamic else enum expect external final finally for fun get if import in infix init inline inner interface internal is lateinit noinline object open operator out override package private protected public reified return sealed set super suspend tailrec this throw try typealias val var vararg when where while value",
                 types: "Any Unit Nothing Int Long Short Byte Double Float Boolean Char String List Map Set Array",
                 literals: "true false null", attribute: "@", capitalizedTypes: true),
        Language("scala", "Scala", ext: ["scala", "sc", "sbt"],
                 line: slashComments, block: cBlock, nested: true, strings: [StringRule("\"\"\"", escape: nil, multiline: true), StringRule("\""), StringRule("'")],
                 keywords: "abstract case catch class def do else enum export extends final finally for forSome given if implicit import lazy match new object override package private protected return sealed super then this throw trait try type using val var while with yield",
                 types: "Int Long Double Float Boolean Char String Unit Any AnyRef Nothing Option List Map Seq Vector",
                 literals: "true false null None Nil", attribute: "@", capitalizedTypes: true),
        Language("groovy", "Groovy", ext: ["groovy", "gradle", "gvy"], files: ["Jenkinsfile"],
                 line: slashComments, block: cBlock, strings: [StringRule("'''", multiline: true), StringRule("\"\"\"", multiline: true), StringRule("\""), StringRule("'")],
                 keywords: "abstract as assert break case catch class const continue def default do else enum extends final finally for goto if implements import in instanceof interface new package private protected public return static super switch this throw throws trait try var while",
                 types: "boolean byte char double float int long short void String Object",
                 literals: "true false null", attribute: "@", capitalizedTypes: true),
        Language("go", "Go", ext: ["go"],
                 line: slashComments, block: cBlock, strings: [StringRule("`", escape: nil, multiline: true), StringRule("\""), StringRule("'")],
                 keywords: "break case chan const continue default defer else fallthrough for func go goto if import interface map package range return select struct switch type var",
                 types: "bool byte complex64 complex128 error float32 float64 int int8 int16 int32 int64 rune string uint uint8 uint16 uint32 uint64 uintptr any comparable",
                 literals: "true false nil iota",
                 builtins: "append cap clear close complex copy delete imag len make max min new panic print println real recover"),
        Language("rust", "Rust", ext: ["rs"],
                 line: slashComments, block: cBlock, nested: true, strings: [StringRule("r#\"", "\"#", escape: nil, multiline: true), StringRule("b\"", "\""), StringRule("\"", multiline: true)],
                 keywords: "as async await break const continue crate dyn else enum extern fn for if impl in let loop match mod move mut pub ref return self Self static struct super trait type union unsafe use where while yield macro_rules",
                 types: "bool char f32 f64 i8 i16 i32 i64 i128 isize str u8 u16 u32 u64 u128 usize String Vec Option Result Box Rc Arc HashMap HashSet",
                 literals: "true false None Some Ok Err", attribute: "#", capitalizedTypes: true),
        Language("zig", "Zig", ext: ["zig", "zon"],
                 line: ["//"], strings: [StringRule("\""), StringRule("'")],
                 keywords: "addrspace align allowzero and anyframe anytype asm async await break callconv catch comptime const continue defer else enum errdefer error export extern fn for if inline linksection noalias noinline nosuspend opaque or orelse packed pub resume return struct suspend switch test threadlocal try union unreachable usingnamespace var volatile while",
                 types: "bool f16 f32 f64 f80 f128 i8 i16 i32 i64 i128 isize u8 u16 u32 u64 u128 usize void type anyerror noreturn comptime_int comptime_float",
                 literals: "true false null undefined", attribute: "@", capitalizedTypes: true),
        Language("nim", "Nim", ext: ["nim", "nims", "nimble"],
                 line: hashLine, block: [CommentPair("#[", "]#")], nested: true, strings: [StringRule("\"\"\"", escape: nil, multiline: true), StringRule("\""), StringRule("'")],
                 keywords: "addr and as asm bind block break case cast concept const continue converter defer discard distinct div do elif else end enum except export finally for from func if import in include interface is isnot iterator let macro method mixin mod not notin object of or out proc ptr raise ref return shl shr static template try tuple type using var when while xor yield",
                 types: "int int8 int16 int32 int64 uint float float32 float64 bool char string seq array set",
                 literals: "true false nil", capitalizedTypes: true),
        Language("d", "D", ext: ["d", "di"],
                 line: slashComments, block: [CommentPair("/*", "*/"), CommentPair("/+", "+/")], nested: true, strings: [StringRule("`", escape: nil, multiline: true), StringRule("\""), StringRule("'")],
                 keywords: "abstract alias align asm assert auto body break case cast catch class const continue debug default delegate delete deprecated do else enum export extern final finally for foreach foreach_reverse function goto if immutable import in inout interface invariant is lazy mixin module new nothrow out override package pragma private protected public pure ref return scope shared static struct super switch synchronized template this throw try typeid typeof union unittest version while with",
                 types: "bool byte ubyte short ushort int uint long ulong float double real char wchar dchar string void size_t",
                 literals: "true false null", attribute: "@", capitalizedTypes: true),
        Language("dart", "Dart", ext: ["dart"],
                 line: slashComments, block: cBlock, strings: [StringRule("'''", multiline: true), StringRule("\"\"\"", multiline: true), StringRule("\""), StringRule("'")],
                 keywords: "abstract as assert async await base break case catch class const continue covariant default deferred do dynamic else enum export extends extension external factory final finally for get hide if implements import in interface is late library mixin new on operator part required rethrow return sealed set show static super switch sync this throw try typedef var void when while with yield",
                 types: "int double num bool String List Map Set Future Stream Object dynamic Never",
                 literals: "true false null", attribute: "@", capitalizedTypes: true),
        Language("javascript", "JavaScript", ext: ["js", "mjs", "cjs", "jsx"],
                 line: slashComments, block: cBlock, strings: jsStrings,
                 keywords: jsKeywords, literals: jsLiterals, builtins: jsBuiltins, attribute: "@", identifierExtras: ["$"], capitalizedTypes: true),
        Language("typescript", "TypeScript", ext: ["ts", "tsx", "mts", "cts"],
                 line: slashComments, block: cBlock, strings: jsStrings,
                 keywords: jsKeywords + tsExtras, types: tsTypes, literals: jsLiterals, builtins: jsBuiltins, attribute: "@", identifierExtras: ["$"], capitalizedTypes: true),
        Language("python", "Python", ext: ["py", "pyw", "pyi", "pyx", "gyp"], files: ["SConstruct", "SConscript", "BUCK", "Tiltfile"],
                 line: hashLine, strings: [StringRule("\"\"\"", multiline: true), StringRule("'''", multiline: true), StringRule("f\"", "\""), StringRule("r\"", "\"", escape: nil), StringRule("b\"", "\""), StringRule("\""), StringRule("'")],
                 keywords: "and as assert async await break class continue def del elif else except finally for from global if import in is lambda match case nonlocal not or pass raise return try type while with yield",
                 types: "int float str bool bytes list dict set tuple object complex frozenset bytearray",
                 literals: "True False None self cls",
                 builtins: "print len range open enumerate zip map filter sorted reversed min max sum abs any all isinstance super property staticmethod classmethod",
                 attribute: "@", capitalizedTypes: true),
        Language("ruby", "Ruby", ext: ["rb", "rake", "gemspec", "ru", "rbw"], files: ["Gemfile", "Rakefile", "Podfile", "Fastfile", "Brewfile", "Guardfile", "Vagrantfile"],
                 line: hashLine, block: [CommentPair("=begin", "=end")], strings: [StringRule("\"", multiline: true), StringRule("'", multiline: true), StringRule("`")],
                 keywords: "BEGIN END alias and begin break case class def defined? do else elsif end ensure for if in module next not or redo rescue retry return self super then undef unless until when while yield require require_relative include extend attr_reader attr_writer attr_accessor private protected public lambda proc",
                 literals: "true false nil", variables: ["@", "$"], identifierExtras: ["?", "!"], capitalizedTypes: true),
        Language("php", "PHP", ext: ["php", "phtml", "php3", "php4", "php5", "phps"],
                 line: ["//", "#"], block: cBlock, strings: [StringRule("\"", multiline: true), StringRule("'", multiline: true)],
                 keywords: "abstract and array as break callable case catch class clone const continue declare default do echo else elseif empty enddeclare endfor endforeach endif endswitch endwhile enum extends final finally fn for foreach function global goto if implements include include_once instanceof insteadof interface isset list match namespace new or print private protected public readonly require require_once return static switch throw trait try unset use var while xor yield",
                 types: "int float bool string array object mixed void null iterable callable self parent",
                 literals: "true false null TRUE FALSE NULL", variables: ["$"], capitalizedTypes: true),
        Language("perl", "Perl", ext: ["pl", "pm", "t", "pod"],
                 line: hashLine, block: [CommentPair("=pod", "=cut")], strings: [StringRule("\"", multiline: true), StringRule("'", multiline: true)],
                 keywords: "my our local sub if elsif else unless while until for foreach do last next redo return use no require package BEGIN END and or not eq ne lt gt le ge cmp qw print printf open close die warn eval defined undef",
                 variables: ["$", "@", "%"]),
        Language("lua", "Lua", ext: ["lua", "luau", "rockspec"],
                 line: ["--"], block: [CommentPair("--[[", "]]"), CommentPair("--[==[", "]==]")], strings: [StringRule("[[", "]]", escape: nil, multiline: true), StringRule("\""), StringRule("'")],
                 keywords: "and break do else elseif end for function goto if in local not or repeat return then until while",
                 literals: "true false nil", builtins: "print pairs ipairs require type tostring tonumber setmetatable getmetatable table string math os io coroutine select error assert pcall"),
        Language("r", "R", ext: ["r", "rmd"],
                 line: hashLine, strings: [StringRule("\""), StringRule("'")],
                 keywords: "if else repeat while function for in next break return library require",
                 literals: "TRUE FALSE NULL NA Inf NaN T F NA_integer_ NA_real_ NA_character_",
                 builtins: "c list vector matrix data.frame print cat paste paste0 length sum mean apply lapply sapply", identifierExtras: ["."]),
        Language("julia", "Julia", ext: ["jl"],
                 line: hashLine, block: [CommentPair("#=", "=#")], nested: true, strings: [StringRule("\"\"\"", multiline: true), StringRule("\""), StringRule("'")],
                 keywords: "abstract baremodule begin break catch const continue do else elseif end export finally for function global if import let local macro module mutable primitive quote return struct try type using where while",
                 types: "Int Int8 Int16 Int32 Int64 UInt Float32 Float64 Bool Char String Vector Matrix Array Dict Any Nothing",
                 literals: "true false nothing missing", attribute: "@", identifierExtras: ["!"], capitalizedTypes: true),
        Language("haskell", "Haskell", ext: ["hs", "lhs"],
                 line: ["--"], block: [CommentPair("{-", "-}")], nested: true, strings: [StringRule("\""), StringRule("'")],
                 keywords: "case class data default deriving do else family forall foreign hiding if import in infix infixl infixr instance let module newtype of qualified then type where",
                 literals: "True False Nothing Just Left Right", identifierExtras: ["'"], capitalizedTypes: true),
        Language("ocaml", "OCaml", ext: ["ml", "mli"],
                 block: [CommentPair("(*", "*)")], nested: true, strings: [StringRule("\"")],
                 keywords: "and as assert begin class constraint do done downto else end exception external for fun function functor if in include inherit initializer lazy let match method module mutable new nonrec object of open or private rec sig struct then to try type val virtual when while with",
                 types: "int float bool char string unit list array option ref",
                 literals: "true false None Some", capitalizedTypes: true),
        Language("fsharp", "F#", ext: ["fs", "fsi", "fsx"],
                 line: ["//"], block: [CommentPair("(*", "*)")], strings: [StringRule("\"\"\"", multiline: true), StringRule("\"")],
                 keywords: "abstract and as assert base begin class default delegate do done downcast downto elif else end exception extern for fun function global if in inherit inline interface internal lazy let match member module mutable namespace new not of open or override private public rec return select static struct then to try type upcast use val void when while with yield",
                 types: "int float bool char string unit list array option seq decimal byte",
                 literals: "true false null None Some", preprocessor: "#", capitalizedTypes: true),
        Language("elixir", "Elixir", ext: ["ex", "exs", "heex"], files: ["mix.lock"],
                 line: hashLine, strings: [StringRule("\"\"\"", multiline: true), StringRule("\""), StringRule("'")],
                 keywords: "after alias and case catch cond def defdelegate defexception defguard defimpl defmacro defmodule defp defprotocol defstruct do else end fn for if import in not or quote raise receive require rescue try unless unquote use when with",
                 literals: "true false nil", attribute: "@", identifierExtras: ["?", "!"], capitalizedTypes: true),
        Language("erlang", "Erlang", ext: ["erl", "hrl"], files: ["rebar.config"],
                 line: ["%"], strings: [StringRule("\"")],
                 keywords: "after and andalso band begin bnot bor bsl bsr bxor case catch cond div end fun if let not of or orelse receive rem try when xor module export import define record include behaviour spec type",
                 literals: "true false undefined ok error", variables: ["?"], capitalizedTypes: true),
        Language("clojure", "Clojure", ext: ["clj", "cljs", "cljc", "edn"],
                 line: [";"], strings: [StringRule("\"", multiline: true)],
                 keywords: "def defn defn- defmacro defmulti defmethod defprotocol defrecord deftype fn let letfn if if-not when when-not cond case do loop recur try catch finally throw ns require import quote var and or not",
                 literals: "true false nil", builtins: "map filter reduce first rest cons conj assoc dissoc get println str count",
                 variables: [":"], identifierExtras: ["-", "?", "!", "*", ">", "<", "=", "/"]),
        Language("lisp", "Lisp & Scheme", ext: ["lisp", "lsp", "cl", "el", "scm", "ss", "rkt", "sld", "fnl"],
                 line: [";"], block: [CommentPair("#|", "|#")], nested: true, strings: [StringRule("\"", multiline: true)],
                 keywords: "define define-syntax defun defmacro defvar defparameter defconst defstruct defclass defmethod lambda let let* letrec if cond case when unless and or not begin progn setq setf set! quote loop do require provide module",
                 literals: "t nil #t #f", variables: [":", "'"], identifierExtras: ["-", "?", "!", "*", ">", "<", "=", "/", "+"]),
        Language("elm", "Elm", ext: ["elm"],
                 line: ["--"], block: [CommentPair("{-", "-}")], nested: true, strings: [StringRule("\"\"\"", multiline: true), StringRule("\""), StringRule("'")],
                 keywords: "alias as case else exposing if import in let module of port then type where",
                 literals: "True False Nothing Just", capitalizedTypes: true),
        Language("crystal", "Crystal", ext: ["cr"],
                 line: hashLine, strings: [StringRule("\""), StringRule("'")],
                 keywords: "abstract alias annotation as asm begin break case class def do else elsif end ensure enum extend for fun if in include instance_sizeof is_a? lib macro module next of out pointerof private protected require rescue responds_to? return select self sizeof struct super then type typeof uninitialized union unless until verbatim when while with yield",
                 literals: "true false nil", variables: ["@", "$"], identifierExtras: ["?", "!"], capitalizedTypes: true),
        Language("shell", "Shell", ext: ["sh", "bash", "zsh", "ksh", "command", "bashrc", "zshrc", "profile", "envrc"], files: [".bashrc", ".zshrc", ".bash_profile", ".zprofile", ".profile", ".envrc", "PKGBUILD"],
                 line: hashLine, strings: [StringRule("\"", multiline: true), StringRule("'", escape: nil, multiline: true), StringRule("`")],
                 keywords: "if then else elif fi case esac for select while until do done in function time coproc return exit break continue local export readonly declare typeset unset shift source alias set trap eval exec",
                 literals: "true false",
                 builtins: "echo printf read cd pwd test cat grep sed awk find xargs ls rm cp mv mkdir chmod chown curl git sudo",
                 variables: ["$"], identifierExtras: ["-"]),
        Language("fish", "Fish", ext: ["fish"],
                 line: hashLine, strings: [StringRule("\""), StringRule("'")],
                 keywords: "and begin break builtin case command continue else end exit for function if in not or return set switch while",
                 literals: "true false", builtins: "echo printf string math test contains status", variables: ["$"], identifierExtras: ["-"]),
        Language("powershell", "PowerShell", ext: ["ps1", "psm1", "psd1"],
                 line: hashLine, block: [CommentPair("<#", "#>")], strings: [StringRule("@\"", "\"@", escape: nil, multiline: true), StringRule("\"", escape: "`"), StringRule("'", escape: nil)],
                 keywords: "begin break catch class continue data define do dynamicparam else elseif end enum exit filter finally for foreach from function if in param process return switch throw trap try until using var while workflow",
                 literals: "$true $false $null", caseInsensitive: true, variables: ["$"], identifierExtras: ["-"]),
        Language("batch", "Batch", ext: ["bat", "cmd"],
                 line: ["REM ", "rem ", "::"], strings: [StringRule("\"")],
                 keywords: "call cd chdir cls copy del dir echo else endlocal errorlevel exist exit for goto if in md mkdir move not pause popd pushd rd ren rmdir set setlocal shift start type",
                 caseInsensitive: true, variables: ["%"], lineCommentsAtStart: true),
        Language("applescript", "AppleScript", ext: ["applescript", "scpt.txt"],
                 line: ["--", "#"], block: [CommentPair("(*", "*)")], nested: true, strings: [StringRule("\"")],
                 keywords: "about above after against and apart from around as aside from at back before beginning behind below beneath beside between but by considering contain contains continue copy div does eighth else end equal equals error every exit false fifth first for fourth from front get given global if ignoring in instead of into is it its last local me middle mod my ninth not of on onto or out of over prop property put ref reference repeat return returning script second set seventh since sixth some tell tenth that the then third through thru timeout times to transaction true try until where while whose with without",
                 caseInsensitive: true),
        Language("sql", "SQL", ext: ["sql", "ddl", "dml", "psql", "mysql", "pgsql"],
                 line: ["--", "#"], block: cBlock, strings: [StringRule("'", escape: nil), StringRule("\"", escape: nil), StringRule("`", escape: nil)],
                 keywords: "add all alter and any as asc begin between by case check column commit constraint create cross database default delete desc distinct drop else end exists foreign from full group having if in index inner insert intersect into is join key left like limit not null offset on or order outer primary procedure references replace returning right rollback select set table then to transaction trigger truncate union unique update using values view when where with over partition window",
                 types: "int integer bigint smallint tinyint decimal numeric float real double varchar char text boolean date time timestamp datetime blob json jsonb uuid serial",
                 literals: "true false null",
                 builtins: "count sum avg min max coalesce now cast concat lower upper substring length round",
                 caseInsensitive: true),
        Language("graphql", "GraphQL", ext: ["graphql", "gql", "graphqls"],
                 line: hashLine, strings: [StringRule("\"\"\"", multiline: true), StringRule("\"")],
                 keywords: "query mutation subscription fragment on type interface union enum scalar input extend schema directive implements repeatable",
                 types: "Int Float String Boolean ID", literals: "true false null", attribute: "@", variables: ["$"], capitalizedTypes: true),
        Language("protobuf", "Protocol Buffers", ext: ["proto"],
                 line: slashComments, block: cBlock, strings: [StringRule("\""), StringRule("'")],
                 keywords: "syntax edition import weak public package option message enum service rpc returns stream oneof map reserved extensions extend optional required repeated to max",
                 types: "double float int32 int64 uint32 uint64 sint32 sint64 fixed32 fixed64 sfixed32 sfixed64 bool string bytes",
                 literals: "true false", capitalizedTypes: true),
        Language("thrift", "Thrift", ext: ["thrift"],
                 line: ["//", "#"], block: cBlock, strings: [StringRule("\""), StringRule("'")],
                 keywords: "namespace include cpp_include typedef enum struct union exception service extends throws oneway required optional const",
                 types: "bool byte i8 i16 i32 i64 double string binary list set map void",
                 literals: "true false", capitalizedTypes: true),
        Language("html", "HTML", ext: ["html", "htm", "xhtml", "shtml", "vue", "svelte", "astro", "erb", "hbs", "handlebars", "mustache", "jinja", "j2", "twig", "liquid"],
                 mode: .markup),
        Language("xml", "XML", ext: ["xml", "svg", "xsd", "xsl", "xslt", "plist", "rss", "atom", "xib", "storyboard", "csproj", "fsproj", "vbproj", "props", "targets", "resx", "wsdl", "xaml", "kml", "gpx", "opml", "dae", "entitlements", "xcscheme", "xcsettings", "sdef", "tmx", "xliff", "xlf", "pom"],
                 mode: .markup),
        Language("css", "CSS", ext: ["css"], mode: .css, block: cBlock),
        Language("scss", "SCSS & Sass", ext: ["scss", "sass"], mode: .css, line: slashComments, block: cBlock, variables: ["$"]),
        Language("less", "Less", ext: ["less"], mode: .css, line: slashComments, block: cBlock, variables: ["@"]),
        Language("json", "JSON", ext: ["json", "jsonc", "json5", "jsonl", "ndjson", "geojson", "topojson", "webmanifest", "har", "jsonld", "avsc", "babelrc", "eslintrc", "prettierrc"], files: [".babelrc", ".eslintrc", ".prettierrc", "composer.lock", "Pipfile.lock", "flake.lock", ".watchmanconfig"],
                 mode: .json, line: slashComments, block: cBlock),
        Language("yaml", "YAML", ext: ["yaml", "yml"], files: [".clang-format", ".clang-tidy", ".gemrc"], mode: .yaml),
        Language("toml", "TOML", ext: ["toml"], files: ["Cargo.lock", "Pipfile", "poetry.lock", "uv.lock"], mode: .toml),
        Language("ini", "INI & config", ext: ["ini", "cfg", "conf", "properties", "env", "editorconfig", "gitconfig", "npmrc", "desktop", "service", "inf", "reg", "xcconfig", "strings"], files: [".editorconfig", ".gitconfig", ".npmrc", ".env", ".gitattributes", ".gitmodules", ".flake8", "setup.cfg", "tox.ini", ".pylintrc"],
                 mode: .ini),
        Language("dockerfile", "Dockerfile", ext: ["dockerfile", "containerfile"], files: ["Dockerfile", "Containerfile"],
                 line: hashLine, strings: [StringRule("\""), StringRule("'")],
                 keywords: "FROM RUN CMD LABEL MAINTAINER EXPOSE ENV ADD COPY ENTRYPOINT VOLUME USER WORKDIR ARG ONBUILD STOPSIGNAL HEALTHCHECK SHELL AS",
                 caseInsensitive: true, variables: ["$"], lineCommentsAtStart: true),
        Language("makefile", "Makefile", ext: ["mk", "mak", "make"], files: ["Makefile", "makefile", "GNUmakefile", "BSDmakefile"],
                 line: hashLine, strings: [StringRule("\""), StringRule("'")],
                 keywords: "ifeq ifneq ifdef ifndef else endif include override export unexport define endef vpath .PHONY .DEFAULT .SUFFIXES",
                 builtins: "wildcard patsubst subst filter filter-out foreach shell call eval origin dir notdir basename addprefix addsuffix",
                 variables: ["$"], identifierExtras: ["-", "."]),
        Language("cmake", "CMake", ext: ["cmake"], files: ["CMakeLists.txt"],
                 line: hashLine, strings: [StringRule("\"", multiline: true)],
                 keywords: "add_executable add_library add_subdirectory cmake_minimum_required project set target_link_libraries target_include_directories find_package include if else elseif endif foreach endforeach function endfunction macro endmacro option message install while endwhile return",
                 caseInsensitive: true, variables: ["$"]),
        Language("nix", "Nix", ext: ["nix"],
                 line: hashLine, block: cBlock, strings: [StringRule("''", escape: nil, multiline: true), StringRule("\"", multiline: true)],
                 keywords: "assert else if in inherit let rec then with import",
                 literals: "true false null", builtins: "builtins map toString derivation fetchurl", identifierExtras: ["-", "'"]),
        Language("hcl", "HCL & Terraform", ext: ["tf", "tfvars", "hcl", "nomad"],
                 line: ["#", "//"], block: cBlock, strings: [StringRule("\"")],
                 keywords: "resource data variable output module provider locals terraform for in if else endif endfor dynamic content lifecycle depends_on count for_each backend required_providers",
                 types: "string number bool list map set object tuple any", literals: "true false null"),
        Language("diff", "Diff", ext: ["diff", "patch", "rej"], mode: .diff),
        Language("asm", "Assembly", ext: ["s", "asm", "nasm", "inc"],
                 line: [";", "#", "//"], block: cBlock, strings: [StringRule("\""), StringRule("'")],
                 keywords: "mov movq movl add sub mul imul div idiv inc dec and or xor not shl shr sal sar push pop call ret jmp je jne jz jnz jg jge jl jle ja jb cmp test lea nop int syscall ldr str ldp stp bl blr br cbz cbnz b adr adrp section global extern db dw dd dq resb resw times equ",
                 types: "rax rbx rcx rdx rsi rdi rbp rsp r8 r9 r10 r11 r12 r13 r14 r15 eax ebx ecx edx esi edi ebp esp ax bx cx dx al bl cl dl x0 x1 x2 x3 x4 x5 x6 x7 x8 x9 x29 x30 sp lr pc w0 w1",
                 caseInsensitive: true, preprocessor: "."),
        Language("verilog", "Verilog", ext: ["v", "sv", "svh", "vh"],
                 line: slashComments, block: cBlock, strings: [StringRule("\"")],
                 keywords: "always always_comb always_ff assign begin case casex casez default else end endcase endfunction endmodule endtask for forever function generate if initial inout input integer localparam logic module negedge output parameter posedge reg repeat task while wire",
                 preprocessor: "`"),
        Language("vhdl", "VHDL", ext: ["vhd", "vhdl"],
                 line: ["--"], strings: [StringRule("\"")],
                 keywords: "abs access after alias all and architecture array assert attribute begin block body buffer bus case component configuration constant downto else elsif end entity exit file for function generate generic group if impure in inout is label library linkage loop map mod nand new next nor not null of on open or others out package port procedure process pure range record register rem report return select severity signal subtype then to transport type units until use variable wait when while with xor",
                 types: "std_logic std_logic_vector integer natural boolean bit bit_vector signed unsigned", caseInsensitive: true),
        Language("fortran", "Fortran", ext: ["f", "f90", "f95", "f03", "f08", "for", "ftn"],
                 line: ["!"], strings: [StringRule("\""), StringRule("'")],
                 keywords: "program end subroutine function module use implicit none integer real double precision complex logical character parameter dimension allocatable intent in out inout if then else elseif endif do enddo while call return contains type select case stop write read print format allocate deallocate",
                 literals: ".true. .false.", caseInsensitive: true),
        Language("pascal", "Pascal & Delphi", ext: ["pas", "pp", "dpr", "lpr", "inc.pas"],
                 line: ["//"], block: [CommentPair("{", "}"), CommentPair("(*", "*)")], strings: [StringRule("'", escape: nil)],
                 keywords: "and array as begin case class const constructor destructor div do downto else end except exports file finalization finally for function goto if implementation in inherited initialization inline interface is label library mod nil not object of or out packed procedure program property raise record repeat set shl shr string then threadvar to try type unit until uses var while with xor",
                 types: "integer cardinal shortint smallint longint int64 byte word real double extended boolean char string",
                 literals: "true false nil", caseInsensitive: true),
        Language("ada", "Ada", ext: ["adb", "ads", "ada"],
                 line: ["--"], strings: [StringRule("\"")],
                 keywords: "abort abs abstract accept access aliased all and array at begin body case constant declare delay delta digits do else elsif end entry exception exit for function generic goto if in interface is limited loop mod new not null of or others out overriding package pragma private procedure protected raise range record rem renames requeue return reverse select separate some subtype synchronized tagged task terminate then type until use when while with xor",
                 types: "Integer Natural Positive Float Boolean Character String Duration", literals: "True False", caseInsensitive: true),
        Language("prolog", "Prolog", ext: ["pro", "prolog"],
                 line: ["%"], block: cBlock, strings: [StringRule("\""), StringRule("'")],
                 keywords: "is mod rem not fail true halt assert asserta assertz retract findall bagof setof write writeln nl", capitalizedTypes: true),
        Language("tcl", "Tcl", ext: ["tcl", "tk", "itcl"],
                 line: hashLine, strings: [StringRule("\"")],
                 keywords: "proc set if else elseif for foreach while switch return break continue expr puts global upvar namespace package source eval catch error",
                 variables: ["$"]),
        Language("solidity", "Solidity", ext: ["sol"],
                 line: slashComments, block: cBlock, strings: [StringRule("\""), StringRule("'")],
                 keywords: "pragma solidity import contract interface library is abstract function modifier event emit struct enum mapping public private internal external pure view payable constant immutable returns return if else for while do break continue new delete try catch revert require assert using memory storage calldata",
                 types: "address bool string bytes uint int uint8 uint16 uint32 uint64 uint128 uint256 int256 bytes32",
                 literals: "true false", capitalizedTypes: true),
        Language("glsl", "GLSL, HLSL & Metal", ext: ["glsl", "vert", "frag", "geom", "comp", "tesc", "tese", "hlsl", "fx", "fxh", "metal", "wgsl", "shader", "cginc"],
                 line: slashComments, block: cBlock, strings: [StringRule("\"")],
                 keywords: cFamilyKeywords + " uniform varying attribute in out inout layout precision highp mediump lowp discard kernel vertex fragment device constant threadgroup thread using namespace template",
                 types: "float float2 float3 float4 half half2 half3 half4 int2 int3 int4 vec2 vec3 vec4 mat2 mat3 mat4 sampler2D samplerCube texture2d float4x4 float3x3 bool void int uint",
                 literals: "true false", preprocessor: "#"),
        Language("latex", "LaTeX", ext: ["tex", "sty", "cls", "bib", "ltx"],
                 line: ["%"], strings: [],
                 variables: ["\\"]),
        Language("vim", "Vim script", ext: ["vim", "vimrc"], files: [".vimrc", ".gvimrc"],
                 line: ["\""], strings: [StringRule("'")],
                 keywords: "let set if else elseif endif for endfor while endwhile function endfunction return call command augroup autocmd map nmap vmap imap noremap nnoremap vnoremap inoremap syntax highlight execute echo source",
                 lineCommentsAtStart: true),
        Language("awk", "Awk", ext: ["awk"],
                 line: hashLine, strings: [StringRule("\"")],
                 keywords: "BEGIN END if else while for do break continue next nextfile exit return function delete in getline print printf",
                 builtins: "length substr index split sub gsub match sprintf tolower toupper", variables: ["$"]),
        Language("vb", "Visual Basic", ext: ["vb", "vbs", "bas", "frm", "cls.vb"],
                 line: ["'"], strings: [StringRule("\"", escape: nil)],
                 keywords: "addhandler and andalso as byref byval call case catch class const continue declare default dim do each else elseif end enum erase error event exit finally for friend function get goto handles if implements imports in inherits interface is let loop me mod module mustinherit mustoverride mybase namespace new next not nothing of on option optional or orelse overloads overridable overrides paramarray partial private property protected public raiseevent readonly redim resume return select set shadows shared static step stop structure sub then throw to try typeof until using when while with withevents xor",
                 types: "boolean byte char date decimal double integer long object short single string",
                 literals: "true false nothing", caseInsensitive: true),
        Language("cobol", "COBOL", ext: ["cob", "cbl", "cpy"],
                 line: ["*>"], strings: [StringRule("\""), StringRule("'")],
                 keywords: "identification division program-id environment data working-storage section procedure perform until varying move to display accept compute add subtract multiply divide giving if else end-if evaluate when end-evaluate stop run pic picture value file fd select assign open close read write call using",
                 caseInsensitive: true, identifierExtras: ["-"]),
        Language("gleam", "Gleam", ext: ["gleam"],
                 line: ["//"], strings: [StringRule("\"")],
                 keywords: "as assert case const external fn if import let opaque panic pub todo type use",
                 types: "Int Float String Bool List Result Option Nil", literals: "True False Nil Ok Error", attribute: "@", capitalizedTypes: true),
        Language("v", "V", ext: ["vv", "vsh"],
                 line: slashComments, block: cBlock, strings: [StringRule("\""), StringRule("'"), StringRule("`")],
                 keywords: "as asm assert atomic break const continue defer else enum fn for go goto if import in interface is lock match module mut none or pub return rlock select shared sizeof static struct type typeof union unsafe",
                 types: "bool string i8 i16 int i64 u8 u16 u32 u64 f32 f64 rune voidptr", literals: "true false none", capitalizedTypes: true),
        Language("markdown", "Markdown", ext: ["md", "markdown", "mdown", "mkd", "mkdn", "mdx", "rmarkdown"], mode: .markdown),
        Language("plain", "Plain text", ext: ["txt", "text", "log"], mode: .plain),
    ]

    /// Every language PeekPack colours, without the plain-text fallback.
    static var colouredLanguages: [Language] { all.filter { $0.mode != .plain } }

    private static let byExtension: [String: Language] = {
        var map: [String: Language] = [:]
        for language in all {
            for ext in language.extensions where map[ext] == nil { map[ext] = language }
        }
        return map
    }()

    private static let byFileName: [String: Language] = {
        var map: [String: Language] = [:]
        for language in all {
            for name in language.fileNames where map[name] == nil { map[name] = language }
        }
        return map
    }()

    static let plain: Language = all.first { $0.id == "plain" }!

    static func named(_ id: String) -> Language? { all.first { $0.id == id } }

    /// The language for a file name, by exact name first, then by extension.
    static func forFile(named fileName: String) -> Language? {
        if let byName = byFileName[fileName] { return byName }
        let ext = (fileName as NSString).pathExtension.lowercased()
        if ext.isEmpty {
            // Dot files such as ".zshrc".
            if fileName.hasPrefix(".") { return byExtension[String(fileName.dropFirst()).lowercased()] }
            return nil
        }
        return byExtension[ext]
    }

    /// The language a `#!` line names, for scripts without an extension.
    static func forShebang(_ firstLine: Substring) -> Language? {
        guard firstLine.hasPrefix("#!") else { return nil }
        let words = firstLine.dropFirst(2).split(separator: " ")
        guard var program = words.first.map({ String($0.split(separator: "/").last ?? $0) }) else { return nil }
        if program == "env", words.count > 1 { program = String(words[words.count > 2 && words[1].hasPrefix("-") ? 2 : 1]) }
        let table: [(String, String)] = [
            ("python", "python"), ("ruby", "ruby"), ("node", "javascript"), ("deno", "typescript"), ("bun", "javascript"),
            ("perl", "perl"), ("php", "php"), ("lua", "lua"), ("fish", "fish"), ("pwsh", "powershell"),
            ("osascript", "applescript"), ("swift", "swift"), ("awk", "awk"), ("tclsh", "tcl"), ("Rscript", "r"),
            ("julia", "julia"), ("elixir", "elixir"), ("escript", "erlang"),
            ("bash", "shell"), ("zsh", "shell"), ("sh", "shell"), ("ksh", "shell"), ("dash", "shell"),
        ]
        for (prefix, id) in table where program.hasPrefix(prefix) { return named(id) }
        return nil
    }
}
