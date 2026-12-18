# Multi-Agent Loop

Claude sometimes says a job is finished when it isn't. This plugin is for big, multi-step jobs where that matters. One agent plans the work and hands it out, and the others build it. The planner runs the tests again itself, and an agent that had no part in the work looks for anything they missed. If Claude tries to stop while the tests still fail, a hook sends it back.

Ask for the work in your own words ("split this over several agents and verify it"), or start with `/multi-agent-loop:start`. It needs bash and Perl; batches also need [uv](https://docs.astral.sh/uv/).

The full guide, the options and the list of commands are in the [repository README](https://github.com/JoshOsullivan-au/multi-agent-loop#readme).
