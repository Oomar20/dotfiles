---
name: web-design
description: The user's own workflow for all web design work. Use it FIRST, every time the task creates or changes how something on the web looks - a website, landing page, portfolio, web app screen, dashboard, component, HTML page or artifact, a restyle, a redesign, design variants, or a visual fix - even if the user doesn't say "design". It replaces frontend-design. Covers brief, references, three directions, building the hero first, screenshot checks and a scored critique. Not for backend-only work or native mobile apps.
---

# Web design workflow

The user's words on style win over everything here. This skill replaces `frontend-design`: where a project's instructions name that skill, use this one. Use one design skill per page, because mixing several blurs the result. Take no visual direction from other design skills; look up a UX or accessibility rule in them if you need one.

If the project already has a brand (logo, colours, typeface, guidelines), the page follows it. If the task also needs a new brand or logo, make that first with `ui-ux-pro-max:design` and `ui-ux-pro-max:brand`, then come back here.

## How much of it to use

| Task | Steps |
| --- | --- |
| New page, new site, redesign, variants | All |
| New section, screen or component in an existing design | Read DESIGN.md or the existing styles and follow them, then 5 to 8 |
| Small visual fix (spacing, colour, one element) | Make the change, then 6 on the page it touches |

An existing product keeps its look unless the user asks for a new one.

## 1. Brief

Get four things, from the project first and the user second: what the page is about, who opens it, the one thing they should do, and the real text and data. Ask at most one round of questions. Never design around placeholder text: write believable copy and say it is a sample.

Check every fact the page states against its source (the code, the repo, the user). A README can be wrong.

## 2. References

This step changes the result more than any rule does. Collect three to five and look at each as a screenshot, not as a description.

- Links or images the user gives come first. Ask whether they have any.
- Otherwise open a gallery in the browser: siteinspire.com, godly.website, land-book.com, fontsinuse.com.
- At least one must come from the subject's own world, not from the web: its places, tools, packaging, signs, machines.

Take **one** trait from each (structure, lettering, colour or picture) and write it down. Never copy a whole page, its text or its images.

## 3. Three directions

Build three rough heroes in one HTML file, about 15 lines each, with the real headline. They must differ in all of: main colour, typeface, composition, and what the picture is. Screenshot them together.

Test each one: could a different business use it by changing the name? If yes, drop it. Check it against "Template look" below too. Show the user the screenshot and your pick. If they told you to just decide, continue with your pick.

When the user asks for variants, finish each one as a full page in its own file. When they like one, keep what they liked and change only what they named. Keep versions they set aside, and work on copies.

## 4. DESIGN.md

Write it in the project root, under 40 lines, and follow it on every later page:

- Idea: one sentence
- Colours: 4 to 6 named hex values and where each is used
- Type: display and body face, sizes, and the smallest size the display face stays readable at
- Layout: grid, gutters, what is allowed to touch the screen edge
- Picture: what it shows, how it is drawn or shot, where the light comes from
- Never: what this page must not do

## 5. Build the hero, then the rest

Finish the hero at desktop and phone size before writing another section. If it is not good alone, no section below will save it: go back to step 3.

Then build the other sections. The picture idea should carry information further down the page (lengths, amounts, stages), not repeat as decoration. Fewer sections is usually better: leave out text that explains what the page already shows. Prefer real photos the user has, or something drawn in code. Ask before downloading images, and check their licence.

## 6. Check by machine

```bash
node ~/.claude/skills/web-design/shot.mjs <url or file> <output folder> --full
```

It captures 1440, 768 and 390 px and reports script errors, sideways overflow, low contrast, text under 14px, tiny buttons, broken images and failed fonts. Fix everything real that it reports. Contrast warnings are false for text drawn over an SVG shape or placed outside its parent's box. It skips contrast for text over a gradient or image, and cannot see text drawn over a canvas or a positioned picture, so check those by eye.

Then add the user's own window with `--sizes 1904x822,1440x900,1024x768`. It is wide and short, so check that nothing important falls below the fold.

Capture every state, not only the first view: a filter on, the longest text, dark mode, a menu open. Let the page read its state from the URL (`?for=x`) so the script can reach it, and use `--scroll <selector>` for anything that changes on scroll.

## 7. Critique the screenshots

A clean report does not mean a good page. Look at the images and score each out of 10:

| Score | Weight | Question |
| --- | --- | --- |
| Design | x2 | Is it one idea with one mood, or a pile of parts? |
| Originality | x2 | Which choices could only belong to this subject? Template look: 5 at most |
| Craft | x1 | Spacing, alignment, type sizes, nothing touching by accident |
| Function | x1 | Can a stranger tell what it is and what to do in five seconds? |

Write down the three worst things you can see, with where they are, and fix those. Then:

- Design and originality both 8 or more: do one more craft pass and stop.
- Scores rising: refine.
- Stuck below 7 after two rounds: change direction, don't polish.

Three rounds at most. Keep each round's file, because the best one is often not the last.

For an important page, or when the user asks for a full review, have a separate agent do the scoring. Give it only the brief, the screenshots and the table above, not your reasoning: you will grade your own work too kindly.

## 8. Finish

Use every control with mouse and keyboard, including several fast changes in a row, which is where animations get stuck. Resize the window larger and then smaller again: some layouts grow and never shrink back. Remove one thing that isn't earning its place. Then show the user the desktop and phone screenshots.

## Taste rules

**Template look.** These are what generated pages fall back on. Use one only when the user asks for it or the subject truly calls for it:

- Cream background, high-contrast serif headline, terracotta accent
- Near-black background with one neon green or orange-red accent
- Newspaper layout made of hairlines and narrow columns
- Everything cut into identical rounded cards with the same soft shadow, plus gradient washes
- A big number with a small label and a row of stats as the hero
- Small all-caps label above every heading, `A · B · C` strings, `→` on every link, monospace for small labels
- One word of the headline in italics or another colour
- 01 / 02 / 03 markers on things that are not a sequence

**Boldness.** Put it in one place and keep everything around it quiet.

**Type.** One family, or two that clearly differ. Pick for this subject, not from habit. Set a scale and keep to it. Lines under about 80 characters.

**Structure.** Borders, dividers, numbers and labels must tell the reader something. Otherwise remove them.

**Motion.** One planned moment per page at most, plus motion that answers what the person did. No fade-up on every section and no hover effect on every card. Respect reduced motion.

**Words.** Plain verbs, sentence case, the reader's own terms. A button says what happens ("Save changes") and keeps that name through the whole flow. Errors say what went wrong and how to fix it. Empty screens say what to do next.

**Always, without mentioning it.** Works on a phone, visible keyboard focus, readable contrast. Watch for CSS rules that cancel each other, mostly in the spacing between sections.
