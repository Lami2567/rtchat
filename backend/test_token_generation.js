const https = require('https');
require('dotenv').config();

const API_KEY = process.env.ASSEMBLYAI_API_KEY;

if (!API_KEY) {
    console.error('Error: ASSEMBLYAI_API_KEY not found in .env');
    process.exit(1);
}

console.log('Testing AssemblyAI Real-Time Token Generation...');
const options = {
    hostname: 'api.assemblyai.com',
    path: '/v2/realtime/token',
    method: 'POST',
    headers: {
        'Authorization': API_KEY,
        'Content-Type': 'application/json'
    }
};

const req = https.request(options, (res) => {
    let data = '';
    res.on('data', chunk => data += chunk);
    res.on('end', () => {
        console.log(`Status Code: ${res.statusCode}`);
        console.log(`Response Body: ${data}`);
    });
});

req.on('error', error => {
    console.error('HTTP Request Error:', error);
});
req.write(JSON.stringify({ expires_in: 3600 }));
req.end();
