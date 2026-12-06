export default function SubHeader({ title, note }: { title: string; note: string }) {
  return (
    <div className="sub">
      <h2>{title}</h2>
      {note && <span className="k">{note}</span>}
    </div>
  );
}
