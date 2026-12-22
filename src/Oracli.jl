module Oracli

using Dates: Dates, DateTime, datetime2unix
using TOML: TOML
using TextWrap: println_wrapped
using Base: @kwdef

export @CMD_MAIN, @CMD_SUB
export @CMD_USAGE, @CMD_DESC, @CMD_EPILOG, @CMD_VERSION, @CMD_AUTOHELP
export @ARG_REQ, @ARG_OPT, @ARG_FLAG, @ARG_COUNT, @ARG_MULTI
export @ARG_JULIA
export @POS_REQ, @POS_OPT, @POS_REST
export @ARG_TEST, @ARG_STREAM
export @ARGREL_DEPENDS,
    @ARGREL_CONFLICTS,
    @ARGREL_ATMOSTONE,
    @ARGREL_ATLEASTONE,
    @ARGREL_ONLYONE,
    @ARGREL_ALLORNONE
export @ALLOW_EXTRA, @ARG_GROUP
export argerr, reqarg, badarg, dupkw, unknownkw, duplicate, internalerr

export ArgParseError, ArgHelpRequested, ArgHelpTemplate
export ArgDef, SubcommandDef, CliDef
export JuliaLaunchOption
export RelationExpr, RelAll, RelAny, RelNot
export ArgRelationDef, ArgGroupDef
export relation_expr_members, relation_expr_string
export ArgKind,
    AK_FLAG,
    AK_COUNT,
    AK_OPTION,
    AK_OPTION_MULTI,
    AK_POS_REQUIRED,
    AK_POS_OPTIONAL,
    AK_POS_REST
export clidef, CLIDEFREGISTRY
export HelpStyle, HELP_PLAIN, HELP_COLORED
export HelpLabelStyle, HLS_HIDDEN, HLS_PLAIN, HLS_BOLD, HLS_COLORED
export HelpTheme, HelpFormatOptions, HelpTemplateOptions
export build_help_template
export default_help_template, colored_help_template
export render_help
export parse_cli, run_cli, run_app
export generate_static_help
export generate_app
export load_config_file, merge_cli_sources
export generate_completion
export generate_default_config, save_default_config
export ValidatorSpec
export validator, validator_fn, validator_message, validator_name, validator_resolve_message
export V_AND, V_OR, V_NOT
export V_num_min, V_num_max, V_num_range
export V_num_positive, V_num_nonnegative, V_num_negative, V_num_nonpositive
export V_num_nonzero, V_num_finite, V_num_notnan, V_num_real
export V_num_int, V_num_integer, V_num_float, V_num_percentage
export V_num_gt, V_num_ge, V_num_lt, V_num_le
export V_any_oneof, V_any_in, V_any_notin
export V_any_equal, V_any_notequal
export V_str_len_min, V_str_len_max, V_str_len_eq, V_str_len_range
export V_str_prefix, V_str_suffix, V_str_contains, V_str_substrof, V_str_regex
export V_str_nonempty, V_str_empty
export V_str_ascii, V_str_printable, V_str_nowhitespace
export V_str_url, V_str_email, V_str_uuid
export V_str_lc, V_str_uc, V_str_trimmed
export V_path_exists, V_path_absent
export V_path_isfile, V_path_isdir
export V_path_readable, V_path_writable
export V_path_real, V_path_absolute, V_path_relative, V_path_nottraversal
export V_path_executable, V_path_symlink, V_path_nosymlink, V_path_within
export V_path_nonblank,
    V_path_ext_in, V_path_basename_match, V_path_basename_only, V_path_maxlen
export V_file_readable, V_file_writable, V_file_executable, V_file_creatable
export V_file_output_safe, V_file_nonempty, V_file_empty
export V_file_size_between, V_file_linecount_between
export V_file_newer_than, V_file_older_than
export V_dir_readable, V_dir_writable, V_dir_contains
export V_dir_contains_glob, V_dir_creatable, V_dir_empty, V_dir_nonempty
export index_paths_for
export V_file_has_index,
    V_file_has_any_index, V_file_has_all_indexes, V_file_has_index_groups
export V_bioidx_fa, V_bioidx_gvcf, V_bioidx_xam, V_bioidx_csi
export V_bioidx_blastdb, V_bioidx_hisat2, V_bioidx_star, V_bioidx_diamond
export V_bioidx_bowtie2, V_bioidx_bwa, V_bioidx_salmon, V_bioidx_kallisto
export V_cmd_inpath, V_cmd_executable
export V_cmd_version_ge,
    V_cmd_version_le, V_cmd_version_eq, V_cmd_version_gt, V_cmd_version_lt

"""Create a module-qualified reference to an Oracli implementation binding."""
_gr(name::Symbol) = GlobalRef(@__MODULE__, name)

include("Runtime/types.jl")
include("Runtime/errors.jl")
include("Utils/parser.jl")
include("Help/config.jl")
include("Utils/help.jl")
include("Help/layout.jl")
include("Help/template.jl")
include("Help/render.jl")
include("Help/static.jl")
include("Runtime/messages.jl")
include("Runtime/execution.jl")
include("Runtime/tokenizer.jl")
include("Runtime/option_ops.jl")
include("Runtime/parse_plan.jl")
include("Sources/source_merge.jl")
include("Sources/config_template.jl")
include("Validators/type.jl")
include("Validators/flow.jl")
include("Validators/any.jl")
include("Validators/num.jl")
include("Validators/str.jl")
include("Validators/path.jl")
include("Validators/file.jl")
include("Validators/dir.jl")
include("Validators/cmd.jl")
include("Validators/file_index.jl")
include("Validators/bio_index.jl")
include("Utils/completion.jl")
include("Runtime/api.jl")
include("Runtime/app.jl")
include("Launchers/generate.jl")
include("Compiler/symbols.jl")
include("Compiler/ast_utils.jl")
include("Compiler/errors.jl")
include("Compiler/ir_types.jl")
include("Compiler/semantic_checks.jl")
include("Compiler/dsl_parser.jl")
include("Compiler/parser_codegen.jl")
include("Compiler/build_cmd_main_expr.jl")
include("Compiler/macros/placeholders.jl")
include("Compiler/macros/entrypoints.jl")

end
