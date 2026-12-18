# Input: activity JSON from terminal.sh. Output: SVG for $theme.
def colours:
  if $theme == "dark" then
    {bg: "#0d1117", bar: "#161b22", border: "#30363d", fg: "#c9d1d9", dim: "#8b949e", prompt: "#3fb950", accent: "#58a6ff", tag: "#d2a8ff"}
  else
    {bg: "#ffffff", bar: "#f6f8fa", border: "#d0d7de", fg: "#1f2328", dim: "#656d76", prompt: "#1a7f37", accent: "#0969da", tag: "#8250df"}
  end;

def stars: if . >= 1000 then "\((. / 100 | floor) / 10)k" else tostring end;

def activity: if .commits == 1 then "1 commit" else "\(.commits) commits" end;

def trunc($n): if length > $n then .[:$n - 1] + "…" else . end;

def day:
  .[:10] | strptime("%Y-%m-%d") as $t
  | ($t | mktime | strftime("%d %b") | ltrimstr("0"))
    + (if ($t | mktime | strftime("%Y")) == (now | strftime("%Y")) then "" else " " + ($t | mktime | strftime("%Y")) end);

def span($x; $cls; $text): {x: $x, cls: $cls, text: $text, end: false};
def right($cls; $text): {x: 816, cls: $cls, text: $text, end: true};
def part($cls; $text): {cls: $cls, text: ($text | tostring)};
def rich($x; $parts): {x: $x, cls: "fg", parts: $parts, end: false};
def prompt($cmd): [span(24; "prompt"; "~ $"), span(56; "fg"; $cmd)];

colours as $c
| [
    prompt("owen --top"),
    (.top[] | [span(40; "accent"; .name | trunc(22)), span(240; "tag"; "★ " + (.stars | stars)), span(320; "dim"; .desc | trunc(56))]),
    prompt("owen --now"),
    (if (.now | length) > 0 then
       (.now[] | [span(40; "accent"; .repo | trunc(30)), span(320; "tag"; activity), span(424; "fg"; .msg | trunc(37)), right("dim"; .at | day)])
     else [span(40; "dim"; "nothing public lately")] end),
    prompt("owen --this-week"),
    [rich(40; [part("tag"; .week.total), part("fg"; " contributions · "), part("tag"; .week.commits), part("fg"; " commits · "), part("tag"; .week.prs), part("fg"; " PRs · "), part("tag"; .week.private), part("fg"; " private")])],
    prompt("owen --shipped"),
    (.shipped[] | [span(40; "accent"; .name | trunc(22)), span(240; "tag"; .tag), right("dim"; .at | day)]),
    prompt("owen --blog"),
    (if .post.title != "" then
       [span(40; "fg"; .post.title | trunc(80)), right("dim"; .post.at | day)]
     else [span(40; "dim"; "nothing yet")] end),
    [span(24; "prompt"; "~ $"), span(56; "cursor"; "█")]
  ] as $lines
# Each prompt after the first gets a 10px gap above it.
| ($lines | to_entries | reduce .[] as $e ([];
    . + [(if length == 0 then 60 else .[-1] + 24 end) + (if $e.key > 0 and $e.value[0].cls == "prompt" then 10 else 0 end)])) as $ys
| ($ys[-1] + 20) as $h
| [
    "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"840\" height=\"\($h)\" viewBox=\"0 0 840 \($h)\">",
    "<style>",
    "text{font-family:ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;font-size:14px;white-space:pre}",
    ".fg{fill:\($c.fg)}.dim{fill:\($c.dim)}.prompt{fill:\($c.prompt);font-weight:bold}.accent{fill:\($c.accent)}.tag{fill:\($c.tag)}.title{fill:\($c.dim);font-size:12px}",
    ".l{animation:in .2s ease-out backwards}",
    ".cursor{fill:\($c.fg);animation:blink 1s step-end infinite}",
    "@keyframes in{from{opacity:0}}@keyframes blink{50%{opacity:0}}",
    "</style>",
    "<rect x=\"0.5\" y=\"0.5\" width=\"839\" height=\"\($h - 1)\" rx=\"8\" fill=\"\($c.bg)\" stroke=\"\($c.border)\"/>",
    "<path d=\"M0.5 36V8.5a8 8 0 0 1 8-8h823a8 8 0 0 1 8 8V36z\" fill=\"\($c.bar)\" stroke=\"\($c.border)\"/>",
    "<circle cx=\"20\" cy=\"18\" r=\"6\" fill=\"#ff5f57\"/><circle cx=\"40\" cy=\"18\" r=\"6\" fill=\"#febc2e\"/><circle cx=\"60\" cy=\"18\" r=\"6\" fill=\"#28c840\"/>",
    "<text x=\"420\" y=\"22\" text-anchor=\"middle\" class=\"title\">owen@github: ~</text>",
    ($lines | to_entries[] | .key as $i | .value as $spans
      | "<g class=\"l\" style=\"animation-delay:\($i * 0.15)s\">"
        + ($spans | map(
            "<text x=\"\(.x)\" y=\"\($ys[$i])\" class=\"\(.cls)\"\(if .end then " text-anchor=\"end\"" else "" end)>\(if .parts then (.parts | map("<tspan class=\"\(.cls)\">\(.text | @html)</tspan>") | join("")) else (.text | @html) end)</text>"
          ) | join(""))
        + "</g>"),
    "</svg>"
  ]
| join("\n")
