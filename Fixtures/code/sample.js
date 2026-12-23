// Lays out specimen cards on a grid.
const COLUMNS = 12;
const gutter = 16;

export function layout(cards, width = 960) {
  const column = (width - gutter * (COLUMNS - 1)) / COLUMNS;
  return cards.map((card, index) => ({
    ...card,
    x: (index % 3) * (column * 4 + gutter * 4),
    y: Math.floor(index / 3) * 240,
    label: `Card ${index + 1}`,
  }));
}

async function load(url) {
  const response = await fetch(url);
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  return response.json();
}

console.log(layout([{ name: "Red Hat Text" }, { name: "Red Hat Mono" }]));
