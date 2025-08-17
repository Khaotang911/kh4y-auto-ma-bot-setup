#!/bin/bash

echo "🚀 VPS Trading Bot Auto Installer v1.0"
echo "📅 $(date)"
echo "💻 Starting installation..."

# เช็คว่าเป็น root หรือไม่
if [ "$EUID" -ne 0 ]; then 
    echo "❌ Please run as root (use sudo)"
    exit
fi

# อัพเดตระบบ
echo "📦 Updating Ubuntu system..."
apt update -y
apt upgrade -y

# ติดตั้ง Tools พื้นฐาน
echo "🔧 Installing basic tools..."
apt install -y curl wget nano htop git unzip

# ติดตั้ง Docker
echo "🐳 Installing Docker..."
curl -fsSL https://get.docker.com | sh
systemctl enable docker
systemctl start docker

# ติดตั้ง Docker Compose
echo "📦 Installing Docker Compose..."
curl -L "https://github.com/docker/compose/releases/latest/download/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
chmod +x /usr/local/bin/docker-compose

# ติดตั้ง Python และ Libraries
echo "🐍 Installing Python 3.9 and libraries..."
apt install -y python3.9 python3-pip python3.9-venv

# อัพเกรด pip
python3 -m pip install --upgrade pip

# ติดตั้ง Trading Libraries
echo "📚 Installing trading libraries..."
pip3 install MetaTrader5==5.0.45
pip3 install pandas==2.0.3
pip3 install numpy==1.24.3
pip3 install scikit-learn==1.3.0
pip3 install xgboost==1.7.6
pip3 install joblib==1.3.2
pip3 install pandas-ta==0.3.14b0
pip3 install scipy==1.11.1
pip3 install requests==2.31.0
pip3 install flask==2.3.2
pip3 install pytz==2023.3

# ติดตั้ง Database
echo "🗄️ Installing PostgreSQL..."
apt install -y postgresql postgresql-contrib
systemctl enable postgresql
systemctl start postgresql

echo "⚡ Installing Redis..."
apt install -y redis-server
systemctl enable redis
systemctl start redis

# สร้าง User trader
echo "👤 Creating trader user..."
useradd -m -s /bin/bash trader
echo "trader:trader2024" | chpasswd
usermod -aG docker trader

# สร้าง Directory Structure
echo "📁 Creating directory structure..."
sudo -u trader mkdir -p /home/trader/trading-bot
sudo -u trader mkdir -p /home/trader/trading-bot/saved_model
sudo -u trader mkdir -p /home/trader/trading-bot/config
sudo -u trader mkdir -p /home/trader/trading-bot/logs

# สร้าง manage.sh script
echo "🎛️ Creating management script..."
cat > /home/trader/trading-bot/manage.sh << 'EOF'
#!/bin/bash

case "$1" in
    start)
        echo "🚀 Starting Trading Bot..."
        cd /home/trader/trading-bot
        nohup python3 enhanced_trading_bot.py > logs/bot.log 2>&1 &
        echo $! > bot.pid
        echo "✅ Bot started with PID $(cat bot.pid)"
        ;;
    stop)
        echo "🛑 Stopping Trading Bot..."
        if [ -f bot.pid ]; then
            kill $(cat bot.pid)
            rm bot.pid
            echo "✅ Bot stopped"
        else
            echo "❌ No PID file found"
        fi
        ;;
    restart)
        $0 stop
        sleep 2
        $0 start
        ;;
    status)
        if [ -f bot.pid ] && kill -0 $(cat bot.pid) 2>/dev/null; then
            echo "🟢 Bot is running (PID: $(cat bot.pid))"
        else
            echo "🔴 Bot is not running"
        fi
        ;;
    logs)
        tail -f logs/bot.log
        ;;
    *)
        echo "Usage: $0 {start|stop|restart|status|logs}"
        exit 1
        ;;
esac
EOF

# ให้สิทธิ์ execute
chmod +x /home/trader/trading-bot/manage.sh
chown trader:trader /home/trader/trading-bot/manage.sh

# ตั้งค่า UFW Firewall
echo "🔒 Configuring firewall..."
ufw allow ssh
ufw allow 8080
ufw allow 9000
ufw --force enable

# สร้าง Upload Center (simple)
echo "📤 Creating upload center..."
sudo -u trader mkdir -p /home/trader/upload
cat > /home/trader/upload/server.py << 'EOF'
from flask import Flask, request, render_template_string
import os

app = Flask(__name__)
UPLOAD_FOLDER = '/home/trader/trading-bot'

HTML_TEMPLATE = '''
<!DOCTYPE html>
<html>
<head>
    <title>Trading Bot File Upload</title>
    <style>
        body { font-family: Arial; margin: 40px; background: #f5f5f5; }
        .container { background: white; padding: 30px; border-radius: 10px; box-shadow: 0 2px 10px rgba(0,0,0,0.1); }
        .upload-area { border: 2px dashed #007bff; padding: 40px; text-align: center; margin: 20px 0; }
        button { background: #007bff; color: white; padding: 12px 24px; border: none; border-radius: 5px; cursor: pointer; }
        button:hover { background: #0056b3; }
        .success { color: green; margin: 10px 0; }
        .error { color: red; margin: 10px 0; }
    </style>
</head>
<body>
    <div class="container">
        <h1>🚀 Trading Bot File Upload Center</h1>
        <form method="POST" enctype="multipart/form-data">
            <div class="upload-area">
                <h3>📁 Select Bot Files</h3>
                <input type="file" name="files" multiple accept=".py,.pkl,.json" style="margin: 10px;">
                <br><br>
                <button type="submit">📤 Upload Files</button>
            </div>
        </form>
        {% if message %}
            <div class="{{ 'success' if success else 'error' }}">{{ message }}</div>
        {% endif %}
        <hr>
        <h3>📋 Upload these files:</h3>
        <ul>
            <li>enhanced_trading_bot.py (main bot code)</li>
            <li>xgb_model_auto_ma.pkl (AI model)</li>
            <li>BTCUSD_auto_ma_scaler.pkl (scaler)</li>
            <li>bot_config.json (config file)</li>
        </ul>
    </div>
</body>
</html>
'''

@app.route('/', methods=['GET', 'POST'])
def upload_files():
    if request.method == 'POST':
        files = request.files.getlist('files')
        if files:
            for file in files:
                if file.filename:
                    # Save to appropriate directory
                    if file.filename.endswith('.pkl'):
                        filepath = os.path.join(UPLOAD_FOLDER, 'saved_model', file.filename)
                    elif file.filename.endswith('.json'):
                        filepath = os.path.join(UPLOAD_FOLDER, 'config', file.filename)
                    else:
                        filepath = os.path.join(UPLOAD_FOLDER, file.filename)
                    
                    file.save(filepath)
            return render_template_string(HTML_TEMPLATE, message=f"✅ Uploaded {len(files)} files successfully!", success=True)
        else:
            return render_template_string(HTML_TEMPLATE, message="❌ No files selected", success=False)
    
    return render_template_string(HTML_TEMPLATE)

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=9000, debug=True)
EOF

chown trader:trader /home/trader/upload/server.py

# สร้าง systemd service สำหรับ upload center
cat > /etc/systemd/system/bot-upload.service << EOF
[Unit]
Description=Trading Bot Upload Center
After=network.target

[Service]
Type=simple
User=trader
WorkingDirectory=/home/trader/upload
ExecStart=/usr/bin/python3 server.py
Restart=always

[Install]
WantedBy=multi-user.target
EOF

systemctl enable bot-upload
systemctl start bot-upload

echo "✅ Installation Complete!"
echo ""
echo "🎉 Next Steps:"
echo "1. Upload your bot files: http://YOUR_SERVER_IP:9000"
echo "2. Switch to trader user: su - trader"
echo "3. Go to bot directory: cd trading-bot"
echo "4. Start bot: ./manage.sh start"
echo "5. Check status: ./manage.sh status"
echo ""
echo "📱 URLs:"
echo "📤 Upload Center: http://YOUR_SERVER_IP:9000"
echo "🔑 SSH: ssh trader@YOUR_SERVER_IP"
echo ""
echo "🎯 Bot management commands:"
echo "./manage.sh start    # Start bot"
echo "./manage.sh stop     # Stop bot"
echo "./manage.sh restart  # Restart bot"
echo "./manage.sh status   # Check status"
echo "./manage.sh logs     # View logs"
echo ""
echo "💡 Default trader password: trader2024"
echo "🔒 Remember to change it: passwd"
