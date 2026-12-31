## [Unreleased]

- Use the proxy in `http_proxy` for requests that don't set one with `via_proxy`, except for hosts in `no_proxy`
- For HTTPS URLs, raise `OpenTimeoutError` when that proxy times out connecting, and `ConnectionRefusedError` when it refuses

## [1.1.4] - 2026-11-29

- Filter query and fragment params in logs by key. Before, they were logged unfiltered in the request URL and path
- Filter form-encoded request and response bodies by key
- Filter user info (credentials) in URLs from logs
- Symbols in the filter list now also filter headers, query params and form bodies
- Filter query params, fragments and user info in URL headers (`Location`, `Content-Location`, `Referer`)
- `filter_param` no longer changes the global filter list

## [1.1.2] - 2025-05-27

- Log local and remote addresses

## [1.0.1] - 2025-05-26

- Add SSL min and max version support

## [1.0.0] - 2024-11-05

- Improve error handling by introducing new error base class that makes it easy for users to catch and deal with errors.
- Add more HTTP error classes.


## [0.1.12] - 2024-10-13

- Fix Logging when server returns a UTF-8 response with invalid encoding set in header


## [0.1.0] - 2023-07-03

- Initial release
