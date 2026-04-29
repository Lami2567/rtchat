const fs = require('fs');
const https = require('https');
require('dotenv').config();

const API_KEY = process.env.ASSEMBLYAI_API_KEY;
const FILE_PATH = 'C:\\Users\\USER\\Documents\\Sound Recordings\\testapi.m4a';

if (!API_KEY) {
    console.error('Error: ASSEMBLYAI_API_KEY not found in .env');
    process.exit(1);
}

// 1. Upload audio file
async function uploadAudio(filePath) {
    console.log('Uploading audio to AssemblyAI...');
    return new Promise((resolve, reject) => {
        const fileData = fs.readFileSync(filePath);
        const options = {
            hostname: 'api.assemblyai.com',
            path: '/v2/upload',
            method: 'POST',
            headers: {
                'Authorization': API_KEY,
                'Content-Type': 'application/octet-stream',
                'Transfer-Encoding': 'chunked'
            }
        };

        const req = https.request(options, (res) => {
            let data = '';
            res.on('data', chunk => data += chunk);
            res.on('end', () => {
                if (res.statusCode >= 200 && res.statusCode < 300) {
                    resolve(JSON.parse(data).upload_url);
                } else {
                    reject(`Upload failed: ${res.statusCode} ${data}`);
                }
            });
        });

        req.on('error', e => reject(e));
        req.write(fileData);
        req.end();
    });
}

// 2. Request transcription
async function requestTranscript(audioUrl) {
    console.log('Requesting transcription...');
    return new Promise((resolve, reject) => {
        const payload = JSON.stringify({ audio_url: audioUrl });
        const options = {
            hostname: 'api.assemblyai.com',
            path: '/v2/transcript',
            method: 'POST',
            headers: {
                'Authorization': API_KEY,
                'Content-Type': 'application/json',
                'Content-Length': Buffer.byteLength(payload)
            }
        };

        const req = https.request(options, (res) => {
            let data = '';
            res.on('data', chunk => data += chunk);
            res.on('end', () => {
                if (res.statusCode >= 200 && res.statusCode < 300) {
                    resolve(JSON.parse(data).id);
                } else {
                    reject(`Transcript request failed: ${res.statusCode} ${data}`);
                }
            });
        });

        req.on('error', e => reject(e));
        req.write(payload);
        req.end();
    });
}

// 3. Poll for result
async function pollTranscript(transcriptId) {
    console.log(`Polling status for transcript ${transcriptId}...`);
    return new Promise((resolve, reject) => {
        const interval = setInterval(() => {
            const options = {
                hostname: 'api.assemblyai.com',
                path: `/v2/transcript/${transcriptId}`,
                method: 'GET',
                headers: { 'Authorization': API_KEY }
            };

            const req = https.request(options, (res) => {
                let data = '';
                res.on('data', chunk => data += chunk);
                res.on('end', () => {
                    const parsed = JSON.parse(data);
                    if (parsed.status === 'completed') {
                        clearInterval(interval);
                        resolve(parsed.text);
                    } else if (parsed.status === 'error') {
                        clearInterval(interval);
                        reject(parsed.error);
                    } else {
                        process.stdout.write('.');
                    }
                });
            });

            req.on('error', e => {
                clearInterval(interval);
                reject(e);
            });
            req.end();
        }, 3000);
    });
}

async function run() {
    try {
        const uploadUrl = await uploadAudio(FILE_PATH);
        console.log('Upload complete! URL:', uploadUrl);
        const transcriptId = await requestTranscript(uploadUrl);
        const text = await pollTranscript(transcriptId);
        console.log('\n\n--- SUCCESS! TRANSCRIPT ---');
        console.log(text);
        console.log('---------------------------');
    } catch (e) {
        console.error('\nTest failed:', e);
    }
}

run();
