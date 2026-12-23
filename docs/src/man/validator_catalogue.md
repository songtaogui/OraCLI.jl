# Validator Catalogue

All constructors below are exported by `OraCLI` and return a `ValidatorSpec`, except
the index-path helper, which returns candidate paths. Use `validator_fn(spec)(value)`
to evaluate a descriptor. See [Building Validators](validators.md) for composition,
custom predicates, message precedence, and the contribution checklist. The [API Index](../lib/public.md)
contains full signatures, defaults, edge cases, and detailed docstrings.

This catalogue describes implemented validators, not planned APIs. Future families
must follow the same descriptor contract and receive focused tests and documentation.

## Composition

Short-circuit normalized descriptors in declaration order.

- `V_AND(xs...)`, `V_AND(A, B, C)`: Create a composite validator that succeeds only if all child validators succeed.
- `V_OR(xs...)`, `V_OR(A, B, C)`: Create a composite validator that succeeds if at least one child validator succeeds.
- `V_NOT(x)`: Create a composite validator that negates a child validator.

## Numbers

Bounds, comparisons, sign, and numeric representation predicates. Pay attention to strict versus inclusive bounds and explicit NaN/infinity checks.

- `V_num_min(minv)`: Return a ValidatorSpec that checks `x >= minv`.
- `V_num_max(maxv)`: Return a ValidatorSpec that checks `x <= maxv`.
- `V_num_range(lo, hi; closed=true)`: Return a ValidatorSpec for numeric range checks.
- `V_num_positive()`: Return a ValidatorSpec that checks `x > 0`.
- `V_num_nonnegative()`: Return a ValidatorSpec that checks `x >= 0`.
- `V_num_negative()`: Return a ValidatorSpec that checks `x < 0`.
- `V_num_nonpositive()`: Return a ValidatorSpec that checks `x <= 0`.
- `V_num_nonzero()`: Return a ValidatorSpec that checks `x != 0`.
- `V_num_finite()`: Return a ValidatorSpec that checks whether `x` is finite.
- `V_num_notnan()`: Return a ValidatorSpec that checks whether `x` is not NaN.
- `V_num_real()`: Return a ValidatorSpec that checks whether `x` is a real number.
- `V_num_int()`: Return a ValidatorSpec that checks whether `x` is an integer value.
- `V_num_integer()`: Return a ValidatorSpec that checks whether `x` is an integer value.
- `V_num_float()`: Return a ValidatorSpec that checks whether `x` is an `AbstractFloat`.
- `V_num_percentage()`: Alias of `V_num_range(0, 100; closed=true)`.
- `V_num_gt(v)`: Alias of strict greater-than check `x > v`.
- `V_num_ge(v)`: Alias of greater-or-equal check `x >= v`.
- `V_num_lt(v)`: Alias of strict less-than check `x < v`.
- `V_num_le(v)`: Alias of less-or-equal check `x <= v`.

## Membership and equality

Match supported sets or literal values; these checks do not transform input.

- `V_any_oneof(xs)`, `V_any_oneof(x, xs...)`: Return a ValidatorSpec that checks `x in xs`.
- `V_any_in(xs)`, `V_any_in(x, xs...)`: Return a ValidatorSpec that checks `x in xs`. Alias of [`V_any_oneof`](@ref).
- `V_any_notin(xs)`, `V_any_notin(x, xs...)`: Return a ValidatorSpec that checks `x ∉ xs`.
- `V_any_equal(v)`: Return a ValidatorSpec that checks `x == v`.
- `V_any_notequal(v)`: Return a ValidatorSpec that checks `x != v`.

## Strings

Check string shapes and content. URL/email/UUID predicates are syntactic checks, not network or ownership verification.

- `V_str_len_min(n)`: Return a ValidatorSpec that checks `length(x) >= n`.
- `V_str_len_max(n)`: Return a ValidatorSpec that checks `length(x) <= n`.
- `V_str_len_eq(n)`: Return a ValidatorSpec that checks `length(x) == n`.
- `V_str_len_range(lo, hi)`: Return a ValidatorSpec that checks `lo <= length(x) <= hi`.
- `V_str_prefix(prefix)`: Return a ValidatorSpec that checks `startswith(String(x), prefix)`.
- `V_str_suffix(suffix)`: Return a ValidatorSpec that checks `endswith(String(x), suffix)`.
- `V_str_contains(substr)`: Return a ValidatorSpec that checks `occursin(substr, String(x))`.
- `V_str_substrof(pstr)`: Return a ValidatorSpec that checks whether `String(x)` is a substring of `pstr`.
- `V_str_regex(re)`: Return a ValidatorSpec that checks `occursin(re, String(x))`.
- `V_str_nonempty()`: Return a ValidatorSpec that checks whether `String(x)` is not empty.
- `V_str_empty()`: Return a ValidatorSpec that checks whether `String(x)` is empty.
- `V_str_ascii()`: Return a ValidatorSpec that checks whether all characters are ASCII.
- `V_str_printable()`: Return a ValidatorSpec that checks whether all characters are printable ASCII (ASCII code points 0x20..0x7E).
- `V_str_nowhitespace()`: Return a ValidatorSpec that checks whether `String(x)` contains no whitespace.
- `V_str_url()`: Return a ValidatorSpec for a simple URL format check.
- `V_str_email()`: Return a ValidatorSpec for a simple email format check.
- `V_str_uuid()`: Return a ValidatorSpec for a simple UUID format check (8-4-4-4-12 hex).
- `V_str_lc()`: Return a ValidatorSpec that checks whether `String(x)` is all lowercase.
- `V_str_uc()`: Return a ValidatorSpec that checks whether `String(x)` is all uppercase.
- `V_str_trimmed()`: Return a ValidatorSpec that checks whether `String(x)` has no leading/trailing whitespace.

## Paths

Keep lexical checks separate from filesystem checks. `V_path_nottraversal` rejects original `..` components; `V_path_within` resolves existing paths and symlinks. Neither prevents time-of-check/time-of-use races.

Permission validators delegate to Julia's `isreadable`, `iswritable`, and
`isexecutable` queries without probing by creating or opening files. Results are
advisory and depend on Julia/platform permission handling. In particular, Windows
ACL handling may produce false negatives for writable files. The writable,
creatable, and output-safe file/directory validators inherit this limitation;
handle actual I/O errors in application code rather than treating them as an
authorization check. `V_path_real` requires the exact canonical spelling returned
by `realpath`, not merely an absolute path.

- `V_path_exists()`: Return a ValidatorSpec that checks `ispath(String(x))`.
- `V_path_absent()`: Return a ValidatorSpec that checks `!ispath(String(x))`.
- `V_path_isfile()`: Return a ValidatorSpec that checks `isfile(String(x))`.
- `V_path_isdir()`: Return a ValidatorSpec that checks `isdir(String(x))`.
- `V_path_readable()`: Return a ValidatorSpec that checks `isreadable(String(x))`.
- `V_path_writable()`: Return a ValidatorSpec that checks `iswritable(String(x))`.
- `V_path_executable()`: Return a ValidatorSpec that checks `isexecutable(String(x))`.
- `V_path_symlink()`: Return a ValidatorSpec that checks whether the path is a symbolic link.
- `V_path_nosymlink()`: Return a ValidatorSpec that checks whether the path is not a symbolic link.
- `V_path_real()`: Return a ValidatorSpec that checks whether `String(x)` equals its canonical `realpath`.
- `V_path_absolute()`: Return a ValidatorSpec that checks `isabspath(String(x))`.
- `V_path_relative()`: Return a ValidatorSpec that checks `!isabspath(String(x))`.
- `V_path_nonblank()`: Return a ValidatorSpec that checks the path string is not blank after `strip`.
- `V_path_nottraversal()`: Return a ValidatorSpec that checks the path does not contain `..` segments.
- `V_path_within(root)`: Return a ValidatorSpec that checks whether `x` is within `root`.
- `V_path_ext_in(exts::AbstractVector{<:AbstractString})`, `V_path_ext_in(exts::AbstractString...)`: Return a ValidatorSpec that checks whether the path extension is in a whitelist.
- `V_path_basename_match(rx)`: Return a ValidatorSpec that checks whether `basename(path)` matches `rx`.
- `V_path_basename_only()`: Return a ValidatorSpec that accepts only a plain basename (no directory components).
- `V_path_maxlen(n)`: Return a ValidatorSpec that checks `length(String(x)) <= n`.

## Files

Inspect accessibility, output suitability, size, line counts, and modification times. These operations may perform filesystem I/O.

- `V_file_readable()`: Return a ValidatorSpec that checks a path exists, is a file, and is readable.
- `V_file_writable()`: Return a ValidatorSpec that checks a path is a file and writable.
- `V_file_executable()`: Return a ValidatorSpec that checks a path exists, is a file, and is executable.
- `V_file_creatable()`: Return a ValidatorSpec that checks whether the parent directory of the target file path exists and is writable.
- `V_file_output_safe()`: Return a ValidatorSpec for output file path safety:
- `V_file_nonempty()`: Return a ValidatorSpec that checks a file exists and its size is greater than zero.
- `V_file_empty()`: Return a ValidatorSpec that checks a file exists and its size is zero.
- `V_file_size_between(min_bytes, max_bytes)`: Return a ValidatorSpec that checks file size is within `[min_bytes, max_bytes]`.
- `V_file_linecount_between(min_lines, max_lines)`: Return a ValidatorSpec that checks text-file line count is within `[min_lines, max_lines]`.
- `V_file_newer_than(ref)`: Return a ValidatorSpec that checks file `mtime(path) > ref_time`.
- `V_file_older_than(ref)`: Return a ValidatorSpec that checks file `mtime(path) < ref_time`.

## Directories

Inspect directory existence/access, contents, glob matches, and creation suitability. Glob scans can be expensive on large trees.

- `V_dir_readable()`: Return a ValidatorSpec that checks a path exists, is a directory, and is readable.
- `V_dir_writable()`: Return a ValidatorSpec that checks a path is a directory and writable.
- `V_dir_contains(paths...; kind=:file, require_all=true)`, `V_dir_contains(paths::AbstractVector{<:AbstractString}; kind=:file, require_all=true)`: Return a ValidatorSpec that checks whether a directory contains specified paths.
- `V_dir_contains_glob(pattern; min_count=1, max_count=typemax(Int), recursive=false)`: Return a ValidatorSpec that checks file entries under a directory matching a glob-like `pattern` (`*` and `?` supported) satisfy count bounds.
- `V_dir_creatable()`: Return a ValidatorSpec that checks whether the target dir is creatable:
- `V_dir_empty()`: Return a ValidatorSpec that checks a directory exists and has no entries.
- `V_dir_nonempty()`: Return a ValidatorSpec that checks a directory exists and has at least one entry.

## Generic companion indexes

Construct candidate index paths using append/replace strategies and combine any/all requirements. These are file-layout checks, not index-content validation.

- `index_paths_for(file; suffixes=String[], replace_ext=String[], strip_all_ext=false, in_dir=nothing)`: Generate candidate index paths for `file`.
- `V_file_has_index(; suffixes=String[], replace_ext=String[], mode=:any, strip_all_ext=false, in_dir=nothing, require_readable=true)`: Return a ValidatorSpec checking index file existence strategy for a data file.
- `V_file_has_any_index(; kwargs...)`: Alias of [`V_file_has_index`](@ref) with `mode=:any`.
- `V_file_has_all_indexes(; kwargs...)`: Alias of [`V_file_has_index`](@ref) with `mode=:all`.
- `V_file_has_index_groups(groups; group_mode=:all, require_readable=true, strip_all_ext=false, in_dir=nothing)`: Grouped index validation.

## Bioinformatics index presets

Convenience layouts for commonly used data/tool formats. These checks verify companion-file presence, not format validity, freshness, or compatibility with every tool version. Prefer a custom generic index validator when a workflow uses a different layout.

- `V_bioidx_fa()`: FASTA index check: `.fai` append-style.
- `V_bioidx_gvcf()`: gVCF/VCF tabix index check: `.tbi` or `.csi`.
- `V_bioidx_xam()`: BAM/CRAM/SAM common index check: `.bai` or `.csi`.
- `V_bioidx_csi()`: Generic `.csi` index check.
- `V_bioidx_blastdb()`: BLAST database index check (common extensions, replacement-style from base name).
- `V_bioidx_hisat2()`: HISAT2 index check (`.1.ht2` ... `.8.ht2`, old style).
- `V_bioidx_star()`: STAR index directory marker check. This validator expects input path to be STAR genomeDir and checks key files.
- `V_bioidx_diamond()`: DIAMOND index check (`.dmnd` replacement-style).
- `V_bioidx_bowtie2()`: Bowtie2 index check (`.1.bt2`...`.4.bt2` and `.rev.1.bt2`, `.rev.2.bt2`).
- `V_bioidx_bwa()`: BWA index check (`.amb`, `.ann`, `.bwt`, `.pac`, `.sa`) append-style.
- `V_bioidx_salmon()`: Salmon index directory check (expects directory with `hash.bin` and `versionInfo.json`).
- `V_bioidx_kallisto()`: Kallisto index check (`.idx` replacement-style).

## External commands

Resolve commands through PATH and optionally invoke a version command. Version checks may spawn a process and have no built-in timeout; do not run them as cheap precompile workloads or treat them as a trust boundary.

- `V_cmd_inpath()`: Return a ValidatorSpec that checks whether command name can be found in `PATH`.
- `V_cmd_executable()`: Return a ValidatorSpec that checks whether command name resolves to an executable file.
- `V_cmd_version_ge(v; vcmd="--version", vreg=r"(\\d+(?:\\.\\d+){0,3})")`: Return a ValidatorSpec that checks command version `>= v`.
- `V_cmd_version_le(v; vcmd="--version", vreg=r"(\\d+(?:\\.\\d+){0,3})")`: Return a ValidatorSpec that checks command version `<= v`.
- `V_cmd_version_eq(v; vcmd="--version", vreg=r"(\\d+(?:\\.\\d+){0,3})")`: Return a ValidatorSpec that checks command version `== v`.
- `V_cmd_version_gt(v; vcmd="--version", vreg=r"(\\d+(?:\\.\\d+){0,3})")`: Return a ValidatorSpec that checks command version `> v`.
- `V_cmd_version_lt(v; vcmd="--version", vreg=r"(\\d+(?:\\.\\d+){0,3})")`: Return a ValidatorSpec that checks command version `< v`.

## Choosing a validator

Compose inexpensive rejection predicates before filesystem or command checks. Use
numeric conversion in the CLI schema (`@ARG_OPT Int ...`) rather than asking a numeric
validator to parse a string. Use separate business error handling for file opens and
process execution even after a validator succeeds. For stream declarations, test each
element with `@ARG_STREAM` or `@ARG_TEST`; aggregate collection policies belong in an
explicit post-parse business check.
