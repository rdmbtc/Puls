const utcDate = new Intl.DateTimeFormat("en-US", {
  year: "numeric",
  month: "short",
  day: "numeric",
  timeZone: "UTC",
});

export function describeReceiptQuestion(question: string) {
  const text = question.trim();
  const match = /^(.+?) at (\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?Z)\?(?:\s+(Resolve\s[\s\S]+))?$/.exec(text);
  if (!match) return { title: text };

  const [, subject, iso, rule] = match;
  const [wholeSecond, fractionalSecond = ""] = iso.slice(0, -1).split(".");
  const milliseconds = fractionalSecond.slice(0, 3).padEnd(3, "0");
  const normalizedDateTime = `${wholeSecond}.${milliseconds}Z`;
  const instant = new Date(normalizedDateTime);
  if (Number.isNaN(instant.valueOf()) || instant.toISOString() !== normalizedDateTime) {
    return { title: text };
  }

  const time = iso.slice(11, 19);
  const title = subject.replace(/\$\d{4,}/g, (amount) => amount.replace(/\B(?=(\d{3})+(?!\d))/g, ","));
  return {
    title: `${title}?`,
    snapshot: { dateTime: iso, label: `${utcDate.format(instant)} · ${time} UTC` },
    rule,
  };
}
