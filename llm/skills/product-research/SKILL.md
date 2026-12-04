---
name: product-research
description: Researches, compares, and recommends products to buy, especially durable goods such as appliances, tools, furniture, and vehicles. Use when the user asks which product to buy, wants options compared or ranked, or wants purchase research written up and filed.
---

# Product Research

Produce purchase recommendations that rest on verified prices, verified
specifications, and evidence about how the product holds up over years of
use. These rules matter most for durable goods: anything with a wear-out or
fatigue-limited failure mode.

## Weigh evidence by what it can observe

Launch reviews and review-site scores measure the product when it is new. A
reviewer has the unit for about two weeks and cannot observe year-four
behavior. Use them for out-of-the-box performance only.

For durability, use two sources with opposite biases:

- **Longitudinal owner surveys** (for example, Consumer Reports' reliability
  surveys) give the failure *rate*. Owners report that a product broke, not
  which part failed or whether it was fixable.
- **Repair-trade sources** (repair technicians, repair-focused communities)
  give the failure *mode* and repairability. Trust their mechanism claims:
  they hold the broken part.

Discount repair-trade claims about failure *frequency*. Shop intake scales
with market share, so "the most commonly repaired brand" is not a failure
rate. When the survey rate and the repair-trade mechanism agree, report the
agreement as the strongest available signal.

A lab score and an owner survey from the same organization can disagree.
They measure different variables; report both and say which one answers the
user's question.

Treat absences as information:

- If the repair trade's preferred product is in a different form factor,
  say so. It can mean the trade considers the whole requested category
  structurally compromised, for example a consumable battery that limits
  product life.
- A community's structural preference (bagged over bagless, for example)
  can omit a whole brand. Report that omission as a category preference, not
  as a verdict on the brand.

## Verify prices and claims

- Look up the current retailer price before putting a number in a comparison
  table. Do not quote prices from memory; a table built on estimated prices
  has to be rebuilt.
- Look up accuracy, capacity, and other performance specifications the same
  way.
- Label confidence per row when review evidence is thin.
- Attribute every durability or performance claim to the specific model. If
  the claim cannot be tied to the model, drop it.

## Read the whole product page

Open the product pages before ranking. Do not rank from search snippets.

1. When the user pastes a page or screenshot, treat it as the primary source.
   It outranks search snippets.
2. Read every part of the page: feature bullets, the details or
   specifications table, and the Q&A. The details table alone is not the page;
   a bullet can state a material or gauge that the table reduces to a generic
   word.
3. Treat a retailer category label as a navigation aid, not a specification.
   Check the manufacturer's catalog, spec sheet, or Q&A for the actual
   attribute, such as material, screen, or approved use.
4. When a retailer page returns 403 or 503 (common for Home Depot, Lowe's,
   GAF, Ace, and Amazon), say so. Label any specification taken from a search
   result "via search summary" and treat it as unverified.
5. When a fetch of a script-rendered page returns only the title, use a
   rendering browser instead of reporting the page as empty.
6. State the condition of each listing: new, used, or refurbished. Do not mix
   them in one ranking without labels.

Do not reject a product that the user names without stating which attribute
fails and the source of that attribute.

## Write the research document

- Strike through disqualified options in place instead of deleting them, so
  the reasoning survives and the option is not researched again.
- Keep an explicit eliminated table with the reason for each elimination,
  such as discontinued, phased out, or failed a test.
- When the analysis ends on a real tradeoff, mark the status
  **decision pending** instead of presenting a winner.
- When the scope changes, redo the research and remove the superseded picks.
  Do not append a scope section to picks that no longer apply; readers take
  them as current.

## File the research

Research files go in the user's Johnny.Decimal system. Use the
`johnny-decimal` skill for the mechanics: finding IDs, listing current
categories, creating files, and updating JDex notes.

- File purchase research under the `82 Products and Purchases` category, in
  the existing ID that fits the product type (for example, Tools, Electronics,
  or Home and Garden). List the current IDs first; do not rely on remembered
  numbers.
- Do not create a new ID for a single purchase decision. A one-time research
  file has no use after the purchase. Use or create a reusable product-type ID
  instead.
- File appliance research with the manuals, in
  `93.10 Household Appliances/<item>_replacement/` (for example,
  `refrigerator_replacement/`), and update the `93.10` JDex note.
