```@raw html
---
layout: home

hero:
  name: "Oracli.jl"
  text: "Define once. Build your CLI."
  tagline: "A declarative, strongly typed CLI framework for Julia."
  image:
    src: /logo.svg
    alt: Oracli.jl
  actions:
    - theme: brand
      text: Get Started
      link: /man/getstarted.md
    - theme: alt
      text: API Reference
      link: /lib/public.md
    - theme: alt
      text: View on GitHub
      link: https://github.com/songtaogui/Oracli.jl
---
```

## Overview

Oracli turns a declarative Julia command schema into a typed command-line parser.
Use it to build research tools, data-processing programs, and application front
ends without maintaining separate definitions for parsing and help output.

The package combines:

- Typed options, repeatable options, counters, and positional arguments.
- Subcommands with independent metadata and typed `NamedTuple` results.
- Value validators, composable validator libraries, and presence-based relations.
- Field-level configuration and environment sources for root and subcommand arguments.
- Customizable help templates, themes, labels, and output widths.
- Early help handling and deferred business loading through `run_app`.
- Native-script or compiled C launchers with Julia startup argument aliases.
- Fixed-width static help that can be printed without starting Julia.
- Completion snippets for Bash, Zsh, and Fish.

**Oracli** now owns the DSL and runtime in one package. `using Oracli` provides
metadata, parsing, rendering, execution wrappers, validators, and packaging helpers.
The former OracliRuntime implementation is included in Oracli; no companion package is published.
See [Architecture and Migration](man/architecture.md) for the seven source layers.

Start with [Get Started](man/getstarted.md), keep the
[Cheat Sheet](man/cheatsheet.md) nearby, and follow the tutorial in navigation
order. [Building Launchers](man/launchers.md) explains how `mycmd --jobs 8 input`
can configure Julia threads before Julia starts. The [API Index](lib/public.md)
provides signatures and reference documentation for the unified public API.
The [Runtime Guide](man/runtime.md), [Building Validators](man/validators.md), and
[Validator Catalogue](man/validator_catalogue.md) also cover standalone runtime usage.

## Requirements and boundaries

The package declares Julia 1.11 or later. An application launcher still needs a
compatible Julia installation and the application project; it is not a bundled
Julia runtime. Static root help bypasses Julia startup, but ordinary command
execution can still load packages and compile methods.

Generated C launchers require a C compiler at build time, not when users invoke
the resulting executable. Native launchers require Bash on Unix or Windows
PowerShell on Windows. Choose C when exact Windows argument fidelity, lower
launcher startup cost, or avoiding shell dependencies matters.
