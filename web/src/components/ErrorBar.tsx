export default function ErrorBar({ error }: { error: string | null }) {
  return <div className="err">{error ? `刷新失败: ${error}` : ""}</div>;
}
