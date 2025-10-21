# Contributing to Commanded Utils

Thank you for your interest in contributing to Commanded Utils! This document provides guidelines for contributing to the project.

## Getting Started

1. Fork the repository
2. Clone your fork:
   ```bash
   git clone https://github.com/YOUR_USERNAME/commanded_utils.git
   cd commanded_utils
   ```
3. Install dependencies:
   ```bash
   mix deps.get
   ```
4. Run tests:
   ```bash
   mix test
   ```

## Development Workflow

1. Create a new branch for your feature or bugfix:
   ```bash
   git checkout -b feature/my-new-feature
   ```

2. Make your changes and ensure tests pass:
   ```bash
   mix test
   mix format
   mix credo
   ```

3. Commit your changes with a descriptive message:
   ```bash
   git commit -m "Add new feature: description"
   ```

4. Push to your fork and submit a pull request

## Pull Request Guidelines

- Update the README.md if you're adding new features
- Add tests for any new functionality
- Ensure all tests pass
- Follow the existing code style
- Update CHANGELOG.md with your changes

## Code Style

- Run `mix format` before committing
- Follow Elixir naming conventions
- Add @moduledoc and @doc for public functions
- Keep functions small and focused

## Running Tests

```bash
# Run all tests
mix test

# Run specific test file
mix test test/commanded_utils/helpers_test.exs

# Run with coverage
mix test --cover
```

## Documentation

To generate documentation locally:

```bash
mix docs
open doc/index.html
```

## Questions?

Feel free to open an issue for any questions or concerns.

Thank you for contributing! 🎉

