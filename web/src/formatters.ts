const dtf = (opts: Intl.DateTimeFormatOptions) =>
  new Intl.DateTimeFormat("zh-CN", { hourCycle: "h23", ...opts });

export const timeFmt = dtf({
  hour: "2-digit",
  minute: "2-digit",
  second: "2-digit",
});

export const fullDateTimeFmt = dtf({
  year: "numeric",
  month: "2-digit",
  day: "2-digit",
  hour: "2-digit",
  minute: "2-digit",
  second: "2-digit",
});

export const axisFmt24 = dtf({
  month: "2-digit",
  day: "2-digit",
  hour: "2-digit",
  minute: "2-digit",
});
