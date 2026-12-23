module PrecompiledCLI

using OraCLI
using PrecompileTools: @compile_workload, @setup_workload

@CMD_MAIN Options begin
    @CMD_DESC "A minimal application with persistent precompile workloads."
    @CMD_AUTOHELP
    @ARG_OPT Int count "-n" "--count" default = 1
    @ARG_TEST count vfun = V_num_positive()
end

"""Execute the example's deliberately side-effect-free business operation."""
function handle(options::Options)
    return options.count
end

"""Run the example CLI and return a process status without terminating Julia."""
function main(args::Vector{String})
    return run_app(handle, Options, args)
end

@setup_workload begin
    workload_output = IOBuffer()
    @compile_workload begin
        main(["--count", "2"])
        run_app(handle, Options, ["--help"]; io=workload_output)
        run_app(handle, Options, ["--count", "invalid"]; err_io=workload_output)
    end
end

end
