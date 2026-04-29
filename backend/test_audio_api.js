const https = require('https');
const fs = require('fs');
require('dotenv').config({ path: '../rtchatui/assets/.env' });

const apiKey = process.env.ASSEMBLYAI_API_KEY;
const audioPath = 'C:\\Users\\USER\\Documents\\Sound Recordings\\testapi.m4a';

async function request(options, data) {
    return new Promise((resolve, reject) => {
        const req = https.request(options, (res) => {
            let d = ''; res.on('data', (c) => d += c);
            res.on('end', () => resolve(JSON.parse(d)));
        });
        req.on('error', reject); if (data) req.write(data); req.end();
    });
}

async function main() {
    try {
        console.log("FINAL ATTEMPT with speech_models: ['universal-2']...");
        const buf = fs.readFileSync(audioPath);
        const u = await request({
            hostname: 'api.assemblyai.com', path: '/v2/upload', method: 'POST',
            headers: { 'authorization': apiKey, 'content-type': 'application/octet-stream', 'content-length': buf.length }
        }, buf);
        
        const t = await request({
            hostname: 'api.assemblyai.com', path: '/v2/transcript', method: 'POST',
            headers: { 'authorization': apiKey, 'content-type': 'application/json' }
        }, JSON.stringify({ 
            audio_url: u.upload_url,
            speech_model: "universal-2" // Trying universal-2 string first
        }));
        
        if (t.error) {
            console.log("STRING FAILED, TRYING LIST...");
            const t2 = await request({
                hostname: 'api.assemblyai.com', path: '/v2/transcript', method: 'POST',
                headers: { 'authorization': apiKey, 'content-type': 'application/json' }
            }, JSON.stringify({ 
                audio_url: u.upload_url,
                speech_models: ["universal-2"] // Trying plural list
            }));
            
            if (t2.error) {
                console.log("LIST ALSO FAILED:", t2.error);
                return;
            }
            console.log("SUCCESS STARTED WITH LIST ID:", t2.id);
            poll(t2.id);
        } else {
            console.log("SUCCESS STARTED WITH STRING ID:", t.id);
            poll(t.id);
        }
    } catch (e) { console.log("CRASH:", e.message); }
}

async function poll(id) {
    console.log("POLLING RESULT...");
    while (true) {
        const res = await request({
            hostname: 'api.assemblyai.com', path: `/v2/transcript/${id}`, method: 'GET',
            headers: { 'authorization': apiKey }
        });
        process.stdout.write(`Status: ${res.status}\r`);
        if (res.status === 'completed') {
            console.log("\n\n--- TRANSCRIPTION RESULT ---");
            console.log(res.text);
            console.log("----------------------------");
            break;
        }
        if (res.status === 'error') {
            console.log("\nPOLL ERROR:", res.error);
            break;
        }
        await new Promise(r => setTimeout(r, 2000));
    }
}

main();
