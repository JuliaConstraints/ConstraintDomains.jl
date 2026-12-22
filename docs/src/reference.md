```@meta
CurrentModule = ConstraintDomains
```

# API reference

## Prepared layouts

```@docs
PreparedDomains
prepare_domains
replace_domain!
accepts_assignment
sample_domains!
```

## Domains and exploration

```@autodocs
Modules = [ConstraintDomains]
Private = false
Filter = t -> !(t in (PreparedDomains, prepare_domains, replace_domain!, accepts_assignment, sample_domains!))
```
