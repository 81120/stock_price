export default function PriceRow({
  price,
  delta,
  color,
  note,
  small = false,
}: {
  price: string;
  delta: string;
  color: string;
  note?: string;
  small?: boolean;
}) {
  return (
    <div className={small ? "price-row small" : "price-row"}>
      <span className="price" style={{ color }}>
        {price}
      </span>
      {delta && (
        <span className="delta" style={{ color }}>
          {delta}
        </span>
      )}
      {note && <span className="dim">{note}</span>}
    </div>
  );
}
