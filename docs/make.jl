using ConstraintDomains
using Documenter

makedocs(;
    root = @__DIR__,
    modules = [ConstraintDomains],
    sitename = "ConstraintDomains.jl",
    remotes = nothing,
    checkdocs = :exports,
    format = Documenter.HTML(prettyurls = false, edit_link = nothing, repolink = nothing),
    pages = [
        "Getting started" => "index.md",
        "Changing domains" => "layouts.md",
        "Memory and concurrency" => "memory.md",
        "API reference" => "reference.md",
    ],
)
