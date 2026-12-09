package cocoismagik.androidstarter;

import android.app.Activity;
import android.os.Bundle;
import android.view.Gravity;
import android.widget.TextView;

public class MainActivity extends Activity {
    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        TextView message = new TextView(this);
        message.setText(R.string.welcome);
        message.setTextSize(24);
        message.setGravity(Gravity.CENTER);
        setContentView(message);
    }
}