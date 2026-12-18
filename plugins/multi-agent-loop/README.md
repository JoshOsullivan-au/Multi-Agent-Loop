# Multi-Agent Loop

Run several Claude agents on one goal and prove the result. Each run has a done check that fails before the work starts, the orchestrator reruns that check itself, a fresh agent reviews the result, and hooks hold the session until the check passes.

Ask for the work in your own words ("split this over several agents and verify it"), or start with `/multi-agent-loop:start`. It needs bash and Perl; batches also need [uv](https://docs.astral.sh/uv/).

The full guide, the options and the list of commands are in the [repository README](https://github.com/JoshOsullivan-au/multi-agent-loop#readme).
