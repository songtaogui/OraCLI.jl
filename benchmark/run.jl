using Oracli
using Statistics: median

@CMD_MAIN BenchmarkOptions begin
    @ARG_OPT Int count "-n" "--count" default = 1
    @ARG_COUNT verbose "-v"
    @ARG_COUNT quiet "-q"
end

function benchmark_parser(arguments; repetitions=1000)
    parse_cli(BenchmarkOptions, arguments)
    bytes = @allocated parse_cli(BenchmarkOptions, arguments)
    samples = Float64[]
    for sample in 1:7
        elapsed = @elapsed begin
            for repetition in 1:repetitions
                parse_cli(BenchmarkOptions, arguments)
            end
        end
        push!(samples, elapsed / repetitions)
    end
    return (seconds=median(samples), bytes=bytes)
end

function benchmark_process(command)
    run(pipeline(command; stdout=devnull, stderr=devnull))
    samples = [
        @elapsed(run(pipeline(command; stdout=devnull, stderr=devnull))) for sample in 1:7
    ]
    return median(samples)
end

println("Julia ", VERSION, "; warmed process caches; seven measured samples")
println("Simple parser: ", benchmark_parser(["-n", "2"]))
for count in (100, 1000, 10000)
    arguments = repeat(["-v", "-q"], count ÷ 2)
    println(
        "Alternating counters, ",
        count,
        " tokens: ",
        benchmark_parser(arguments; repetitions=10),
    )
end
project = dirname(Base.active_project())
println(
    "Fresh Julia seconds: ",
    benchmark_process(`$(Base.julia_cmd()) --startup-file=no -e nothing`),
)
println(
    "Fresh import seconds: ",
    benchmark_process(
        `$(Base.julia_cmd()) --startup-file=no --project=$project -e 'using Oracli'`
    ),
)
