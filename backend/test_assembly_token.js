const https = require('https');
require('dotenv').config({ path: '../rtchatui/assets/.env' });

const apiKey = process.env.ASSEMBLYAI_API_KEY;

const options = {
  hostname: 'api.assemblyai.com',
  path: '/v2/realtime/token',
  method: 'POST',
  headers: {
    'Authorization': apiKey,
    'Content-Type': 'application/json',
    'Content-Length': 30
  }
};

const req = https.request(options, (res) => {
  let data = '';
  res.on('data', chunk => data += chunk);
  res.on('end', () => {
    console.log(`Status Code: ${res.statusCode}`);
    console.log(`Response: ${data}`);
  });
});

req.on('error', error => console.error(error));
req.write(JSON.stringify({ expires_in: 3600 }));
req.end();
