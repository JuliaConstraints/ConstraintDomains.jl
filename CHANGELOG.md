# Changelog

## 1.0.0

Preserve exploration order and reuse sampling storage across draws.
Copy borrowed results when retaining a sample, or pass a destination.

## 0.4.5

Allocate sampling storage on first use and reuse it across draws.
Copy borrowed results before retaining them across calls, or supply your
own destination. Preserve domain order during exploration.
