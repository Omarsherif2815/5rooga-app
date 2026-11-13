// GET /api/payments/paymob/done: where Paymob sends the browser after the
// card page. Only a message: the webhook is what marks the payment paid.
export default function handler(req, res) {
  const ok = req.query?.success === 'true' && req.query?.pending !== 'true';
  const message = ok ? 'Payment received. Go back to 5rooga.' : "Payment didn't go through.";
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  res.status(200).send(`<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>5rooga</title></head>
<body style="margin:0;padding:24px;background:#0D1418;color:#DDE4E8;font-family:sans-serif;font-size:18px">
<p>${message}</p>
</body>
</html>`);
}
