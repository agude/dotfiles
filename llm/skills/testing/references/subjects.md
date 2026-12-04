# Testing Specific Subjects

## Ranking and search order

Ranking is subjective. Do not assert that a query returns a given order,
except trivial cases such as an item containing the query word ranking above
one that does not. Test ranking mechanisms as properties, for example "an
item's score equals its best component's score", and judge ranking quality
with evaluation sets, not unit tests.

## Documentation commands

Source-parsing tests do not verify the documentation commands agents run.
Exercise the public command and inspect its output. Check that:

- a source change appears on the next invocation;
- custom documentation tags survive;
- identifiers containing shell metacharacters reach the lookup intact; and
- the command writes no files into published output.

## Graph traversal

Test traversal depth separately from the number of visited nodes. A shared
visited set detects cycles, but its size is not path depth. Cover exact depth
boundaries, a cycle, and a branching graph whose first sibling is a long dead
end. A short dead end can pass while a global visit budget still hides a node
one hop away on another branch.

## Interacting operations against a reference model

Property-test a state machine, graph traversal, or other behavior with a
clear correctness rule against a small reference implementation.

1. Generate operation sequences over a small key pool so operations collide.
2. Compare the implementation with the model after each step.
3. Introduce a known fault, confirm the generator and assertions expose it,
   then revert the fault.
4. Shrink each failure to a minimal sequence.
5. Keep each confirmed fix reviewable, with a standalone regression test.

See Inanna Malick's
[Property Testing with Agent Swarms](https://recursion.wtf/posts/agents-and-property-tests/).
