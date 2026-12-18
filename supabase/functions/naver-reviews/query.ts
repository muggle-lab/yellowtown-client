function region(address: string) {
  const units: string[] = [];
  for (const word of address.trim().split(/\s+/)) {
    if (!/[가-힣](도|시|군|구)$/.test(word)) break;
    units.push(word);
  }
  if (units[0]?.endsWith("도") && units[1]?.endsWith("시")) units.shift();
  return units;
}

type School = { name: string; address: string };

export function searchQuery(school: School, others: { address: string }[]) {
  const name = '"' + school.name.trim() + '"';
  if (!others.length) return name;
  const units = region(school.address ?? "");
  const sameCity = others.some(other => region(other.address ?? "")[0] === units[0]);
  return [...units.slice(0, sameCity ? 2 : 1), name].join(" ");
}
