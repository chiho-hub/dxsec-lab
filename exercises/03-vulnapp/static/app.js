// 点検記録の一覧を表示する画面側のコード

// 天気情報サービスのAPIキー（点検日の天気を表示するために使う）
// 問題2：画面側のコードは誰でも読めるのに、鍵がそのまま書かれている（ダミーの値です）
const WEATHER_API_KEY = "wx-live-DXSEC-DEMO-7f3a9c21e4b84d0f";

async function loadRecords(currentUser) {
  const res = await fetch("/api/records");
  const records = await res.json();
  // 自分の記録だけを表示する（APIでも本人の記録に限定）
  const mine = records.filter((r) => r.owner === currentUser);
  const tbody = document.getElementById("rows");
  tbody.innerHTML = "";
  for (const r of mine) {
    const tr = document.createElement("tr");
    for (const v of [r.id, r.equipment, r.date, r.result]) {
      const td = document.createElement("td");
      td.textContent = v;
      tr.appendChild(td);
    }
    const link = document.createElement("td");
    const a = document.createElement("a");
    if (r.result === "異常") {
      tr.style.color = "red";
      a.style.color = "inherit";
    }
    a.href = "/records/" + r.id;
    a.textContent = "詳細";
    link.appendChild(a);
    tr.appendChild(link);
    tbody.appendChild(tr);
  }
}

async function addRecord(currentUser) {
  const body = {
    equipment: document.getElementById("equipment").value,
    date: document.getElementById("date").value,
    result: document.getElementById("result").value,
    note: document.getElementById("note").value,
  };
  await fetch("/api/records", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  await loadRecords(currentUser);
}

function weatherUrl(date) {
  return "https://weather.example.invalid/v1/history?date=" + date + "&key=" + WEATHER_API_KEY;
}
