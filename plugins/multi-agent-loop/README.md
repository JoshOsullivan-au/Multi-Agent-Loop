# Multi-Agent Loop

This plugin runs a multi-step job with a team of agents. One agent plans the work and hands it out, and the others build it. The planner runs their tests again before it accepts the work, and an agent that had no part in the job reviews the result. While a run is open, a hook runs the check when Claude is about to stop.

Ask for the work in your own words ("split this over several agents and verify it"), or start with `/multi-agent-loop:start`. It needs bash and Perl; batches also need [uv](https://docs.astral.sh/uv/).

The full guide, the options and the list of commands are in the [repository README](https://github.com/JoshOsullivan-au/multi-agent-loop#readme).
